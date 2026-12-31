defmodule Subscore.Substrate.Pipeline.EntityTagger do
  @moduledoc """
  Phase 3a: Extract named entities from document text using LLM.
  Type-aware — different document types get different extraction prompts.
  Drawings and photos are skipped (drawings use DrawingIndexer instead).
  """

  alias Subscore.Kernel.LLM.Gateway

  @skip_types ~w(drawing photo)
  @max_input_chars 32_000

  @type_prompts %{
    "contract" =>
      "Extract these entity types: companies (with roles like contractor/subcontractor/owner), people (signers, with titles), dates (execution, expiration, start, completion), amounts (contract value, retainage, liquidated damages), scope terms.",
    "spec" =>
      "Extract these entity types: materials (with specifications), manufacturers, standards (ASTM, UL, etc.), quantities.",
    "estimate" =>
      "Extract these entity types: amounts (line item costs, totals), quantities (with units), descriptions of work items.",
    "rfi" =>
      "Extract these entity types: people (author, respondent, with titles), dates (submitted, due, responded), reference numbers.",
    "submittal" =>
      "Extract these entity types: manufacturers, materials (with model numbers), approval status, spec section references.",
    "change_order" =>
      "Extract these entity types: amounts (original, change, revised total), descriptions of changed work, dates, approval status."
  }

  @doc "Extract entities from document text. Skips drawings and photos."
  @spec run(map()) :: {:ok, map()} | {:error, term(), map()}
  def run(%{document: %{document_type: type}} = state) when type in @skip_types do
    {:ok, state}
  end

  def run(state) do
    text = truncate_text(state.extraction.raw_text)
    doc_type = state.document.document_type
    {system_prompt, user_prompt} = build_prompts(doc_type, text)

    task_context = %{
      type: :entity_extraction,
      complexity: :medium,
      organization_id: state.context.organization_id
    }

    prompt_opts = %{
      system_prompt: system_prompt,
      user_prompt: user_prompt
    }

    case Gateway.complete(task_context, prompt_opts) do
      {:ok, %{content: content}} ->
        entities = parse_entities(content)
        {:ok, put_in(state, [:entities], entities)}

      {:error, reason} ->
        # Non-fatal — log error but don't fail the pipeline
        {:ok, update_in(state, [:system, :errors], &[{:entity_tagger, reason} | &1])}
    end
  end

  defp build_prompts(doc_type, text) do
    type_instruction = Map.get(@type_prompts, doc_type, @type_prompts["contract"])

    system_prompt = """
    You are a construction document entity extractor. Extract structured entities from the document text.
    #{type_instruction}
    Return JSON: {"entities": [{"type": "company|person|material|date|amount|standard|reference", "value": "...", "role": "...", "confidence": 0.0-1.0, "source_page": null, "source_text": "...brief excerpt..."}]}
    Only include entities you are confident about (>0.7 confidence).
    Include source_text as a brief excerpt showing where the entity was found.
    """

    {system_prompt, text}
  end

  defp truncate_text(text) when is_binary(text) and byte_size(text) > @max_input_chars do
    String.slice(text, 0, @max_input_chars)
  end

  defp truncate_text(text) when is_binary(text), do: text
  defp truncate_text(_), do: ""

  defp parse_entities(response) when is_binary(response) do
    case Jason.decode(response) do
      {:ok, %{"entities" => entities}} when is_list(entities) ->
        Enum.map(entities, fn e ->
          %{
            type: e["type"],
            value: e["value"],
            role: e["role"],
            confidence: e["confidence"] || 0.0,
            source_page: e["source_page"],
            source_text: e["source_text"]
          }
        end)

      _ ->
        []
    end
  end

  defp parse_entities(_), do: []
end
