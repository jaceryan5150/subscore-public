defmodule Subscore.Substrate.Extraction.RevisionParser do
  @moduledoc """
  Parses and normalizes revision identifiers from drawing text and filenames.

  Construction revisions come in many formats: Rev 2, REVISION B, R01, IFC,
  ADDENDUM-3, ASI-2, CO-1, and date-based (2024-06-15). This module normalizes
  them all to structured `%{type, value}` maps for consistent storage and comparison.
  """

  @revision_patterns [
    {~r/\bREV(?:ISION)?\.?\s*[:\.]?\s*(\d+)\b/i, :numeric},
    {~r/\bREV(?:ISION)?\.?\s*[:\.]?\s*([A-Z])\b/i, :alpha},
    {~r/\bR(0?\d{1,2})\b/, :numeric},
    {~r/\b(IFC|IFB|IFP)\b/, :issue_status},
    {~r/\bIFC-(\d)\b/, :issue_status},
    {~r/\bADDENDUM[-\s]?(\d+)\b/i, :addendum},
    {~r/\bASI[-\s]?(\d+)\b/i, :asi},
    {~r/\bCO[-\s]?(\d+)\b/i, :change_order},
    {~r/(\d{4}-\d{2}-\d{2})/, :date},
    {~r/(\d{2}\/\d{2}\/\d{4})/, :date}
  ]

  @doc "Parse a revision from text. Returns {:ok, %{type, value}} or :error."
  @spec parse_revision(String.t() | nil) :: {:ok, map()} | :error
  def parse_revision(nil), do: :error
  def parse_revision(""), do: :error

  def parse_revision(text) when is_binary(text) do
    @revision_patterns
    |> Enum.find_value(fn {pattern, type} ->
      case Regex.run(pattern, text) do
        [_full, capture] ->
          value = normalize_capture(type, capture)
          {:ok, %{type: type, value: value}}

        _ ->
          nil
      end
    end)
    |> case do
      {:ok, _} = result -> result
      nil -> :error
    end
  end

  @doc "Extract revision from a filename."
  @spec parse_from_filename(String.t() | nil) :: {:ok, map()} | :error
  def parse_from_filename(nil), do: :error

  def parse_from_filename(path) when is_binary(path) do
    path |> Path.basename() |> Path.rootname() |> parse_revision()
  end

  @doc "Normalize a parsed revision map to a display string."
  @spec normalize(map()) :: String.t()
  def normalize(%{type: :numeric, value: v}), do: v
  def normalize(%{type: :alpha, value: v}), do: v
  def normalize(%{type: :issue_status, value: v}), do: v
  def normalize(%{type: :addendum, value: v}), do: "ADD-#{v}"
  def normalize(%{type: :asi, value: v}), do: "ASI-#{v}"
  def normalize(%{type: :change_order, value: v}), do: "CO-#{v}"
  def normalize(%{type: :date, value: v}), do: v

  defp normalize_capture(:numeric, val) do
    trimmed = String.trim_leading(val, "0")
    if trimmed == "", do: "0", else: trimmed
  end

  defp normalize_capture(:issue_status, val), do: String.upcase(val)
  defp normalize_capture(_type, val), do: val
end
