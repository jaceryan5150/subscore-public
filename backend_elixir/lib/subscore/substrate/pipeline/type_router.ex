defmodule Subscore.Substrate.Pipeline.TypeRouter do
  @moduledoc """
  Phase 2: Classify document type and route to type-specific extraction.
  Uses filename classification first (fast, free). Falls back to Claude
  content classification when confidence < 0.7.
  Routes drawing types through DrawingIndexer for sheet extraction.
  """

  alias Subscore.Substrate.{Classifier, DrawingIndexer, ConflictDetector}

  @doc "Classify and route extraction by document type."
  @spec run(map()) :: {:ok, map()}
  def run(state) do
    {doc_type, confidence} = classify(state)

    state =
      state
      |> put_in([:document, :document_type], doc_type)
      |> put_in([:document, :classification_confidence], confidence)

    route_extraction(doc_type, state)
  end

  @confidence_threshold 0.7

  defp classify(state) do
    {:ok, type, confidence} = Classifier.classify_by_filename(state.document.filename)

    if confidence >= @confidence_threshold do
      {type, confidence}
    else
      text = get_in(state, [:extraction, :raw_text]) || ""
      org_id = state.context.organization_id

      case Classifier.classify_by_content(text, state.document.filename, org_id) do
        {:ok, llm_type, llm_conf} when llm_conf > confidence -> {llm_type, llm_conf}
        _ -> {type, confidence}
      end
    end
  end

  defp route_extraction("drawing", state) do
    pages = state.extraction.pages

    sheets =
      Enum.flat_map(pages, fn page ->
        extraction =
          DrawingIndexer.extract_from_text(page.text, filename: state.document.filename)

        if extraction.sheet_number do
          [DrawingIndexer.extraction_to_attrs(extraction, page_number: page.number)]
        else
          []
        end
      end)

    conflicts = ConflictDetector.detect(sheets)

    state =
      state
      |> put_in([:type_results, :drawing_sheets], sheets)
      |> put_in([:type_results, :conflicts], conflicts)

    {:ok, state}
  end

  defp route_extraction(_type, state) do
    # For non-drawing types: extract basic metadata from first page
    first_page = List.first(state.extraction.pages)

    metadata =
      if first_page do
        %{title: extract_title(first_page.text)}
      else
        %{}
      end

    {:ok, put_in(state, [:type_results, :metadata], metadata)}
  end

  defp extract_title(text) do
    text
    |> String.split("\n")
    |> Enum.reject(&(String.trim(&1) == ""))
    |> List.first()
    |> case do
      nil -> nil
      line -> String.trim(line) |> String.slice(0, 200)
    end
  end
end
