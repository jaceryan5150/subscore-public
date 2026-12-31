defmodule SubscoreWeb.GenerationController do
  @moduledoc """
  Handles contract generation requests.

  Accepts a template name, natural language description, and structured
  parameters. Returns a draft contract with generated clause content.
  """
  use SubscoreWeb, :controller

  require Logger

  alias Subscore.Agents.{ContractGenerationAgent, ContractTemplates}
  alias Subscore.Contracts
  alias Subscore.Kernel.EventBus

  @doc "List available contract templates."
  @spec templates(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def templates(conn, _params) do
    templates =
      ContractTemplates.list_templates()
      |> Enum.map(fn t ->
        %{
          name: t.name,
          display_name: t.display_name,
          description: t.description,
          required_fields: t.required_fields,
          optional_fields: t.optional_fields
        }
      end)

    json(conn, %{templates: templates})
  end

  @doc "Generate a draft contract from template + description."
  @spec generate(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def generate(conn, params) do
    with {:ok, validated} <- validate_params(params),
         org_id <- conn.assigns.organization_id,
         request <- Map.put(validated, :organization_id, org_id),
         {:ok, result} <- ContractGenerationAgent.generate(request),
         {:ok, contract} <- persist_draft(result, org_id, conn.assigns.user_id, params) do
      EventBus.broadcast(
        EventBus.org_topic(org_id, "contracts"),
        %{
          type: :contract_generated,
          organization_id: org_id,
          contract_id: contract.id,
          template_name: result.template_name,
          title: contract.title
        }
      )

      conn
      |> put_status(201)
      |> json(%{
        contract: %{
          id: contract.id,
          title: contract.title,
          status: contract.status
        },
        contract_text: result.contract_text,
        generated_clauses: result.generated_clauses,
        notes: result.notes,
        risk_considerations: result.risk_considerations
      })
    else
      {:error, :template_not_found} ->
        conn |> put_status(400) |> json(%{error: "Unknown template name"})

      {:error, :missing_fields, fields} ->
        conn
        |> put_status(400)
        |> json(%{error: "Missing required fields: #{Enum.join(fields, ", ")}"})

      {:error, reason} ->
        Logger.error("Contract generation failed: #{inspect(reason)}")
        conn |> put_status(500) |> json(%{error: "Failed to generate contract"})
    end
  end

  # --- Private ---

  defp validate_params(params) do
    template_name = params["template_name"]
    description = params["description"]
    parameters = params["parameters"] || %{}

    cond do
      is_nil(template_name) or is_nil(description) ->
        {:error, :missing_fields, ["template_name", "description"]}

      true ->
        {:ok,
         %{
           template_name: template_name,
           description: description,
           parameters: parameters
         }}
    end
  end

  defp persist_draft(result, org_id, user_id, params) do
    project_name = params["parameters"]["project_name"] || "Untitled Contract"

    Contracts.create_draft_contract(%{
      title: project_name,
      organization_id: org_id,
      uploaded_by_user_id: user_id,
      source_file_url: "generated://#{result.template_name}",
      gc_name: params["parameters"]["owner_name"] || params["parameters"]["gc_name"],
      project_name: project_name
    })
  end
end
