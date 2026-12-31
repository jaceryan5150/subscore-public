defmodule Subscore.Substrate.Extraction.IssueStatusParser do
  @moduledoc """
  Parses construction document issue status from drawing text.

  Values match the DrawingSheet schema's issue_status enum:
  for_construction, for_review, preliminary, as_built, record, other.
  """

  # Order matters: more specific patterns must come before general ones.
  # "NOT FOR CONSTRUCTION" must match before "FOR CONSTRUCTION".
  @status_patterns [
    {~r/\bNOT\s+FOR\s+CONSTRUCTION\b/i, "preliminary"},
    {~r/\bPRELIMINARY\b/i, "preliminary"},
    {~r/\b(ISSUED\s+)?FOR\s+CONSTRUCTION\b/i, "for_construction"},
    {~r/\bIFC\b/, "for_construction"},
    {~r/\b(ISSUED\s+)?FOR\s+(REVIEW|BID|PERMIT)\b/i, "for_review"},
    {~r/\bIFR\b/, "for_review"},
    {~r/\bIFB\b/, "for_review"},
    {~r/\bIFP\b/, "for_review"},
    {~r/\bAS[\s-]?BUILT\b/i, "as_built"},
    {~r/\bRECORD\s+DRAWINGS?\b/i, "as_built"},
    {~r/\bRECORD\s+SET\b/i, "record"}
  ]

  @doc "Parse issue status from text. Returns {:ok, status} or :error."
  @spec parse(String.t() | nil) :: {:ok, String.t()} | :error
  def parse(nil), do: :error
  def parse(""), do: :error

  def parse(text) when is_binary(text) do
    @status_patterns
    |> Enum.find_value(fn {pattern, status} ->
      if Regex.match?(pattern, text), do: {:ok, status}
    end)
    |> case do
      {:ok, _} = result -> result
      nil -> :error
    end
  end
end
