defmodule Subscore.Agents.ContractGenerationAgent do
  @moduledoc """
  Generates draft contracts from templates and natural language descriptions.

  Pipeline:
  1. Select template by name
  2. Fill known parameters into skeleton
  3. Send remaining placeholders to Claude for clause generation
  4. Merge generated clauses into the filled skeleton
  5. Return the complete draft with metadata

  The agent is a pure-function module — no GenServer needed since generation
  is a single synchronous request/response cycle.
  """

  require Logger

  alias Subscore.Agents.ContractTemplates
  alias Subscore.Kernel.LLM.{Gateway, PromptRegistry}

  @type generation_request :: %{
          organization_id: String.t(),
          template_name: String.t(),
          description: String.t(),
          parameters: map()
        }

  @type generation_result :: %{
          contract_text: String.t(),
          generated_clauses: map(),
          template_name: String.t(),
          notes: [String.t()],
          risk_considerations: [String.t()]
        }

  @doc "Generate a draft contract from a template and natural language description."
  @spec generate(generation_request()) :: {:ok, generation_result()} | {:error, term()}
  def generate(%{template_name: template_name} = request) do
    with {:ok, template} <- ContractTemplates.get_template(template_name),
         filled_skeleton <- ContractTemplates.fill_skeleton(template, request.parameters),
         {:ok, llm_response} <- generate_clauses(request, template, filled_skeleton),
         {:ok, parsed} <- parse_response(llm_response) do
      contract_text = merge_clauses(filled_skeleton, parsed["clauses"] || %{})

      {:ok,
       %{
         contract_text: contract_text,
         generated_clauses: parsed["clauses"] || %{},
         template_name: template_name,
         notes: parsed["notes"] || [],
         risk_considerations: parsed["risk_considerations"] || []
       }}
    else
      {:error, :not_found} -> {:error, :template_not_found}
      {:error, reason} -> {:error, reason}
    end
  end

  # --- Private ---

  defp generate_clauses(request, template, filled_skeleton) do
    {:ok, prompt} = PromptRegistry.get(:contract_generation)

    params_text =
      request.parameters
      |> Enum.map(fn {k, v} -> "- #{k}: #{v}" end)
      |> Enum.join("\n")

    system_prompt = prompt.system

    user_prompt =
      PromptRegistry.render(prompt.user, %{
        template_type: template.display_name,
        description: request.description,
        template_skeleton: filled_skeleton,
        parameters: params_text
      })

    task_context = %{
      type: :generation,
      organization_id: request.organization_id
    }

    case Gateway.complete(task_context, %{
           system_prompt: system_prompt,
           user_prompt: user_prompt
         }) do
      {:ok, %{content: content}} -> {:ok, content}
      {:error, reason} -> {:error, reason}
    end
  end

  defp parse_response(response) do
    case Jason.decode(response) do
      {:ok, parsed} -> {:ok, parsed}
      {:error, _} -> {:error, :invalid_llm_response}
    end
  end

  defp merge_clauses(skeleton, clauses) do
    Enum.reduce(clauses, skeleton, fn {placeholder, content}, acc ->
      String.replace(acc, "{{#{placeholder}}}", content)
    end)
  end
end
