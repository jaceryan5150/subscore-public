defmodule Subscore.Substrate.DrawingIndexer do
  @moduledoc """
  Orchestrates drawing sheet extraction from PDF text.

  Pipeline: text -> TitleBlockFilter -> SheetParser + RevisionParser +
  DisciplineDetector + IssueStatusParser -> ConfidenceScorer -> structured result.

  Falls back to filename parsing when text extraction yields insufficient data.
  """

  alias Subscore.Substrate.Extraction.{
    TitleBlockFilter,
    SheetParser,
    RevisionParser,
    DisciplineDetector,
    IssueStatusParser,
    ConfidenceScorer
  }

  @type extraction :: %{
          sheet_number: String.t() | nil,
          revision: String.t() | nil,
          discipline: String.t() | nil,
          title: String.t() | nil,
          issue_status: String.t() | nil,
          confidence: ConfidenceScorer.result()
        }

  @doc """
  Extract drawing metadata from page text with optional filename fallback.

  Options:
  - `:filename` -- original filename for fallback parsing
  """
  @spec extract_from_text(String.t() | nil, keyword()) :: extraction()
  def extract_from_text(text, opts \\ []) do
    filename = Keyword.get(opts, :filename)
    title_block = TitleBlockFilter.extract(text)

    # Try text extraction first, fall back to filename
    sheet_number = extract_sheet_number(title_block, filename)
    revision = extract_revision(title_block, filename)
    discipline = extract_discipline(sheet_number, title_block)
    issue_status = extract_issue_status(title_block)
    title = extract_title(title_block, filename)

    extraction = %{
      sheet_number: sheet_number,
      revision: revision,
      discipline: discipline,
      title: title,
      issue_status: issue_status
    }

    confidence = ConfidenceScorer.score(extraction)

    Map.put(extraction, :confidence, confidence)
  end

  @doc "Convert an extraction result to DrawingSheet changeset attributes."
  @spec extraction_to_attrs(extraction(), keyword()) :: map()
  def extraction_to_attrs(extraction, opts \\ []) do
    page_number = Keyword.get(opts, :page_number)

    %{
      "sheet_number" => extraction.sheet_number,
      "revision" => extraction.revision,
      "discipline" => extraction.discipline,
      "title" => extraction.title,
      "issue_status" => extraction.issue_status,
      "page_number" => page_number
    }
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Map.new()
  end

  # --- Private extraction helpers ---

  defp extract_sheet_number(title_block, filename) do
    case SheetParser.parse_sheet_number(title_block) do
      {:ok, sn} ->
        sn

      :error ->
        case SheetParser.parse_from_filename(filename) do
          {:ok, sn} -> sn
          :error -> nil
        end
    end
  end

  defp extract_revision(title_block, filename) do
    parsed =
      case RevisionParser.parse_revision(title_block) do
        {:ok, rev} ->
          rev

        :error ->
          case RevisionParser.parse_from_filename(filename) do
            {:ok, rev} -> rev
            :error -> nil
          end
      end

    if parsed, do: RevisionParser.normalize(parsed), else: nil
  end

  defp extract_discipline(sheet_number, title_block) do
    disc = if sheet_number, do: DisciplineDetector.detect(sheet_number), else: "other"

    if disc == "other" do
      DisciplineDetector.detect_from_text(title_block)
    else
      disc
    end
  end

  defp extract_issue_status(title_block) do
    case IssueStatusParser.parse(title_block) do
      {:ok, status} -> status
      :error -> nil
    end
  end

  defp extract_title(title_block, filename) do
    # Drawing title blocks in pdftotext -layout output often have the title
    # as short ALL-CAPS lines. With wide pages, the title may appear at the
    # end of a long line mixed with drawing notes. We split on multiple spaces
    # to extract right-side fragments, then look for title-like candidates.
    segments =
      title_block
      |> String.split("\n")
      |> Enum.flat_map(fn line ->
        # Split wide lines on large whitespace gaps (8+ spaces) to separate
        # left-side drawing notes from right-side title block content
        String.split(line, ~r/\s{8,}/)
      end)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    candidates =
      segments
      |> Enum.reject(&Regex.match?(~r/^[A-Z]{1,2}-?\d{3,4}$/, &1))
      |> Enum.reject(
        &Regex.match?(~r/(ENGINEER|CONTRACTOR|ARCHITECT|Corp\.|Inc\.|LLC|MANAGER)/i, &1)
      )
      |> Enum.reject(&Regex.match?(~r/^\s*[\•\-]\s/, &1))
      |> Enum.filter(&(String.length(&1) > 5 and String.length(&1) < 60))
      |> Enum.filter(&Regex.match?(~r/^[A-Z][A-Z\s\-\/\.\,\(\)]+$/, &1))
      |> Enum.reject(&Regex.match?(~r/(CORNER GUARD|ACCENT|SCHEDULE FOR|ALL\s)/i, &1))

    title =
      case candidates do
        [] ->
          title_from_filename(filename)

        lines ->
          # Prefer the longest ALL-CAPS candidate (likely the actual title)
          Enum.max_by(lines, &String.length/1)
      end

    # Ensure title fits in DB varchar(255)
    if title && String.length(title) > 255, do: String.slice(title, 0, 255), else: title
  end

  defp title_from_filename(nil), do: nil

  defp title_from_filename(filename) do
    filename
    |> Path.basename()
    |> Path.rootname()
    |> String.replace(~r/^[A-Z]{1,2}-?\d{3,4}-?/, "")
    |> String.replace(~r/-Rev\.?\d+$/i, "")
    |> String.replace("-", " ")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
    |> case do
      "" -> nil
      title -> title
    end
  end
end
