defmodule Subscore.Substrate.Extraction.ConfidenceScorer do
  @moduledoc """
  Additive confidence scoring for drawing sheet extraction results.

  Scoring weights: sheet_number(40) + revision(30) + discipline(20) + issue_status(10) = 100.
  Levels: 90-100 = high, 60-89 = medium, <60 = low.
  """

  @weights %{
    sheet_number: 40,
    revision: 30,
    discipline: 20,
    issue_status: 10
  }

  @type result :: %{score: non_neg_integer(), level: :high | :medium | :low}

  @doc "Score an extraction result. Input is a map with sheet_number, revision, discipline, title, issue_status."
  @spec score(map()) :: result()
  def score(extraction) when is_map(extraction) do
    total =
      @weights
      |> Enum.reduce(0, fn {field, weight}, acc ->
        if present?(Map.get(extraction, field)), do: acc + weight, else: acc
      end)

    %{score: total, level: level(total)}
  end

  @doc "Classify a numeric score into a confidence level."
  @spec level(non_neg_integer()) :: :high | :medium | :low
  def level(score) when score >= 90, do: :high
  def level(score) when score >= 60, do: :medium
  def level(_score), do: :low

  defp present?(nil), do: false
  defp present?(""), do: false
  defp present?("other"), do: false
  defp present?(_), do: true
end
