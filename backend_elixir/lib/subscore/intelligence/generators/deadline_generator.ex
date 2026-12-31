defmodule Subscore.Intelligence.Generators.DeadlineGenerator do
  @moduledoc """
  Generates deadline reminder insights for estimates approaching their bid due date.

  Scans in-progress estimates with a bid_due_date within 7 days and creates
  "deadline_reminder" proactive insights. Skips estimates that already have
  an active reminder to avoid duplicates.
  """

  import Ecto.Query

  require Logger

  alias Subscore.Intelligence
  alias Subscore.Intelligence.ProactiveInsight
  alias Subscore.Repo

  @lookahead_days 7

  @doc "Run the deadline generator for a single organization."
  @spec run(String.t()) :: {:ok, [ProactiveInsight.t()]}
  def run(org_id) do
    today = Date.utc_today()
    horizon = Date.add(today, @lookahead_days)

    estimates = upcoming_estimates(org_id, today, horizon)

    insights =
      estimates
      |> Enum.reject(&reminder_exists?(org_id, &1.id))
      |> Enum.flat_map(fn estimate ->
        days_until = Date.diff(estimate.bid_due_date, today)

        case Intelligence.create_insight(%{
               organization_id: org_id,
               insight_type: "deadline_reminder",
               title: "Bid deadline in #{days_until} days: #{estimate.name}",
               description:
                 "Estimate \"#{estimate.name}\" has a bid due date of " <>
                   "#{Date.to_iso8601(estimate.bid_due_date)}. " <>
                   "#{days_until} day(s) remaining.",
               confidence: 1.0,
               source_type: "estimate",
               source_id: estimate.id,
               metadata: %{
                 "days_until" => days_until,
                 "bid_due_date" => Date.to_iso8601(estimate.bid_due_date),
                 "estimate_name" => estimate.name
               }
             }) do
          {:ok, insight} ->
            [insight]

          {:error, reason} ->
            Logger.error(
              "DeadlineGenerator: failed to create insight for estimate #{estimate.id}: #{inspect(reason)}"
            )

            []
        end
      end)

    {:ok, insights}
  end

  # --- Private ---

  defp upcoming_estimates(org_id, today, horizon) do
    Subscore.Estimating.Estimate
    |> where([e], e.organization_id == ^org_id)
    |> where([e], e.status == "in_progress")
    |> where([e], not is_nil(e.bid_due_date))
    |> where([e], e.bid_due_date >= ^today and e.bid_due_date <= ^horizon)
    |> Repo.all()
  end

  defp reminder_exists?(org_id, estimate_id) do
    ProactiveInsight
    |> where([i], i.organization_id == ^org_id)
    |> where([i], i.source_id == ^estimate_id)
    |> where([i], i.insight_type == "deadline_reminder")
    |> where([i], i.status in ["active", "surfaced"])
    |> Repo.exists?()
  end
end
