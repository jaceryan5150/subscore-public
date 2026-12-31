defmodule Subscore.Intelligence.Generators.RiskPatternGenerator do
  @moduledoc """
  Detects risk concentration patterns across an organization's desk items.

  When 3 or more active desk items have urgency_score >= 70.0, this indicates
  a systemic risk pattern worth surfacing. Creates a "pattern_detected" insight
  so the user sees it in the conversation bar before they ask.
  """

  import Ecto.Query

  alias Subscore.Intelligence
  alias Subscore.Intelligence.ProactiveInsight
  alias Subscore.Repo

  @high_risk_threshold 70.0
  @concentration_minimum 3

  @doc "Run the risk pattern generator for a single organization."
  @spec run(String.t()) :: {:ok, [ProactiveInsight.t()]}
  def run(org_id) do
    if pattern_exists?(org_id) do
      {:ok, []}
    else
      desk_items = Intelligence.list_desk_items(org_id, limit: 100)

      high_risk_items =
        Enum.filter(desk_items, fn item -> item.urgency_score >= @high_risk_threshold end)

      if length(high_risk_items) >= @concentration_minimum do
        create_pattern_insight(org_id, high_risk_items)
      else
        {:ok, []}
      end
    end
  end

  # --- Private ---

  defp create_pattern_insight(org_id, high_risk_items) do
    count = length(high_risk_items)
    avg_score = Enum.sum(Enum.map(high_risk_items, & &1.urgency_score)) / count

    {:ok, insight} =
      Intelligence.create_insight(%{
        organization_id: org_id,
        insight_type: "pattern_detected",
        title: "#{count} high-risk items detected",
        description:
          "#{count} active desk items have urgency scores above " <>
            "#{trunc(@high_risk_threshold)}. Average score: " <>
            "#{Float.round(avg_score, 1)}. Review recommended.",
        confidence: min(count / 5, 1.0),
        source_type: "desk_item",
        source_id: "risk_pattern_#{org_id}",
        metadata: %{
          "high_risk_count" => count,
          "average_urgency" => Float.round(avg_score, 1),
          "item_ids" => Enum.map(high_risk_items, & &1.id)
        }
      })

    {:ok, [insight]}
  end

  defp pattern_exists?(org_id) do
    ProactiveInsight
    |> where([i], i.organization_id == ^org_id)
    |> where([i], i.insight_type == "pattern_detected")
    |> where([i], i.status in ["active", "surfaced"])
    |> Repo.exists?()
  end
end
