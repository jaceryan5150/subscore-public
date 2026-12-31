defmodule Subscore.Substrate.Extraction.TitleBlockFilter do
  @moduledoc """
  Isolates the title block region from full-page drawing text.

  Construction drawing title blocks are typically in the bottom-right
  of the sheet. For text extracted via pdftotext -layout, this means
  the last ~15-20% of lines contain the sheet number, revision,
  discipline, title, and engineer information.
  """

  # Real drawing PDFs have hundreds of lines; title block is the bottom ~20%.
  # For shorter text (under ~50 lines), we take a larger ratio to avoid
  # missing title block content that sits further up in sparse output.
  @title_block_ratio_long 0.20
  @title_block_ratio_short 0.65
  @short_threshold 50

  @doc "Extract the title block region from full page text. Returns the bottom ~20% of lines."
  @spec extract(String.t() | nil) :: String.t()
  def extract(nil), do: ""
  def extract(""), do: ""

  def extract(text) when is_binary(text) do
    lines = String.split(text, "\n")
    total = length(lines)

    if total <= 10 do
      text
    else
      ratio =
        if total <= @short_threshold, do: @title_block_ratio_short, else: @title_block_ratio_long

      skip = round(total * (1.0 - ratio))
      lines |> Enum.drop(skip) |> Enum.join("\n") |> String.trim()
    end
  end
end
