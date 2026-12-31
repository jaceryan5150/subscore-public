defmodule Subscore.Agents.ClauseTypingAgent do
  @moduledoc """
  Phase 2 of the analysis pipeline: classify each clause into one of 13 types.

  Strategy:
  - Batch clauses into groups of 5 for LLM efficiency
  - Send each batch to LLM Gateway (classification task → Sonnet)
  - Parse JSON response, match back to clause indices
  - Rules-based keyword fallback for LLM errors
  """

  alias Subscore.Kernel.LLM.Gateway
  alias Subscore.Kernel.LLM.PromptRegistry

  @batch_size 5

  @doc """
  Run clause classification on all clauses in state.
  Returns `{:ok, updated_state}` or `{:error, reason, state}`.
  """
  def run(state) do
    clauses = state.clauses

    classified =
      clauses
      |> Enum.chunk_every(@batch_size)
      |> Enum.flat_map(&classify_batch(&1, state.context.organization_id))

    updated_state =
      state
      |> Map.put(:clauses, classified)
      |> put_in([:system, :current_agent], :clause_typing)

    {:ok, updated_state}
  end

  defp classify_batch(batch, org_id) do
    clauses_text =
      batch
      |> Enum.map(fn c -> "[#{c.index}] #{c.text}" end)
      |> Enum.join("\n\n")

    {:ok, %{user: user_template}} = PromptRegistry.get(:clause_classification)
    {:ok, %{system: system_prompt}} = PromptRegistry.get(:clause_classification)

    user_prompt = PromptRegistry.render(user_template, %{clauses: clauses_text})

    task_context = %{type: :classification, complexity: :medium, organization_id: org_id}
    prompt_opts = %{system_prompt: system_prompt, user_prompt: user_prompt}

    case Gateway.complete(task_context, prompt_opts, cache: false) do
      {:ok, %{content: content}} ->
        merge_classifications(batch, content)

      {:error, _reason} ->
        Enum.map(batch, &fallback_classify/1)
    end
  end

  defp merge_classifications(batch, content) do
    case parse_json_array(content) do
      {:ok, classifications} ->
        index_map = Map.new(classifications, fn c -> {c["index"], c} end)

        Enum.map(batch, fn clause ->
          case Map.get(index_map, clause.index) do
            nil ->
              fallback_classify(clause)

            classification ->
              Map.merge(clause, %{
                clause_type: classification["clauseType"],
                sub_type: classification["subType"]
              })
          end
        end)

      {:error, _} ->
        Enum.map(batch, &fallback_classify/1)
    end
  end

  defp parse_json_array(content) do
    # Extract JSON array from response (may have markdown wrapping)
    cleaned =
      content
      |> String.replace(~r/```json\s*/, "")
      |> String.replace(~r/```\s*/, "")
      |> String.trim()

    case Jason.decode(cleaned) do
      {:ok, list} when is_list(list) -> {:ok, list}
      {:ok, _} -> {:error, :not_array}
      {:error, _} = err -> err
    end
  end

  @doc "Keyword-based fallback classification when LLM is unavailable."
  def fallback_classify(clause) do
    text = String.downcase(clause.text)

    {type, sub_type} = keyword_match(text)

    Map.merge(clause, %{clause_type: type, sub_type: sub_type})
  end

  @keyword_rules [
    {"indemnity", "general", ["indemnif", "hold harmless", "defense obligation"]},
    {"payment", "general", ["payment", "retainage", "invoice", "pay-if-paid", "pay-when-paid"]},
    {"liquidated_damages", "general", ["liquidated damages", "per day penalty", "delay damages"]},
    {"termination", "general", ["terminat", "cure period", "notice of termination"]},
    {"insurance", "general",
     ["insurance", "general liability", "workers compensation", "umbrella"]},
    {"warranty", "general", ["warrant", "defect correction"]},
    {"change_orders", "general", ["change order", "modification", "amendment"]},
    {"dispute_resolution", "general", ["arbitrat", "mediat", "litigation", "governing law"]},
    {"schedule", "general",
     ["schedule", "milestone", "time is of the essence", "completion date"]},
    {"scope_of_work", "general", ["scope of work", "specification", "deliverable"]},
    {"safety", "general", ["safety", "osha", "incident reporting", "hazard"]},
    {"confidentiality", "general",
     ["confidential", "non-disclosure", "trade secret", "proprietary"]}
  ]

  defp keyword_match(text) do
    Enum.find_value(@keyword_rules, {"other", "general"}, fn {type, sub, keywords} ->
      if Enum.any?(keywords, &String.contains?(text, &1)) do
        {type, sub}
      end
    end)
  end
end
