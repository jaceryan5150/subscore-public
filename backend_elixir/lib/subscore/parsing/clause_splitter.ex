defmodule Subscore.Parsing.ClauseSplitter do
  @moduledoc """
  Splits raw contract text into individual clause segments.

  Strategy:
  1. Split on double newlines (paragraph boundaries)
  2. Filter out segments shorter than 50 chars (headers, noise)
  3. Detect numbered/ALL-CAPS headings and attach them to following text
  4. Assign sequential indices
  """

  @min_clause_length 50

  @doc """
  Split raw text into clause maps.

  Returns a list of `%{index: i, heading: h, text: t}`.
  """
  def split(text) when is_binary(text) do
    text
    |> normalize_whitespace()
    |> split_paragraphs()
    |> merge_headings()
    |> filter_short()
    |> assign_indices()
  end

  defp normalize_whitespace(text) do
    text
    |> String.replace(~r/\r\n/, "\n")
    |> String.replace(~r/\t/, " ")
  end

  defp split_paragraphs(text) do
    text
    |> String.split(~r/\n\s*\n/, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp merge_headings(paragraphs) do
    paragraphs
    |> Enum.reduce([], fn para, acc ->
      if heading?(para) and acc != [] do
        # Attach heading to next paragraph (we'll reverse later)
        [{para, nil} | acc]
      else
        case acc do
          [{heading, nil} | rest] ->
            [{heading, para} | rest]

          _ ->
            [{nil, para} | acc]
        end
      end
    end)
    |> Enum.reverse()
    |> Enum.map(fn
      {heading, nil} -> %{heading: heading, text: heading}
      {nil, text} -> %{heading: detect_inline_heading(text), text: text}
      {heading, text} -> %{heading: heading, text: text}
    end)
  end

  defp filter_short(clauses) do
    Enum.filter(clauses, fn %{text: text} ->
      String.length(text) >= @min_clause_length
    end)
  end

  defp assign_indices(clauses) do
    clauses
    |> Enum.with_index()
    |> Enum.map(fn {clause, idx} -> Map.put(clause, :index, idx) end)
  end

  @doc "Detect if a paragraph is a section heading."
  def heading?(text) do
    trimmed = String.trim(text)
    short = String.length(trimmed) < 80

    numbered = Regex.match?(~r/^\d+[\.\)]\s/, trimmed)
    lettered = Regex.match?(~r/^[A-Z][\.\)]\s/, trimmed)
    all_caps = trimmed == String.upcase(trimmed) and String.length(trimmed) > 3
    article_header = Regex.match?(~r/^(ARTICLE|SECTION|PART)\s+/i, trimmed)

    short and (numbered or lettered or all_caps or article_header)
  end

  defp detect_inline_heading(text) do
    case Regex.run(~r/^(\d+[\.\)]\s+[^\n]+)/, text) do
      [_, heading] ->
        String.trim(heading)

      nil ->
        case Regex.run(~r/^([A-Z][A-Z\s]{2,}[A-Z])[\.\:\s]/, text) do
          [_, heading] -> String.trim(heading)
          nil -> nil
        end
    end
  end
end
