defmodule Subscore.Integrations.QuickBooks.Analytics do
  @moduledoc """
  Financial snapshot aggregation from QuickBooks data.

  Computes daily rollup metrics from synced invoices, payments, and estimates:
  - Revenue total
  - AR aging (current, 30-day, 60-day, 90+ day)
  - Payment velocity (average days to payment, per-customer breakdown)
  - Open invoice count
  - Margin by project (when project tracking enabled)

  Snapshots are stored in the financial_snapshots table with a unique constraint
  on (organization_id, snapshot_date, period_type) to prevent duplicate rollups.
  """

  require Logger

  alias Subscore.Repo
  alias Subscore.Integrations.QuickBooks.FinancialSnapshot

  import Ecto.Query

  @doc """
  Create a daily financial snapshot for an organization from synced QB data.

  Uses upsert semantics — if a snapshot already exists for the same org/date/period,
  it will be updated with the new metrics.
  """
  @spec create_daily_snapshot(String.t(), map()) ::
          {:ok, FinancialSnapshot.t()} | {:error, term()}
  def create_daily_snapshot(organization_id, metrics) do
    today = Date.utc_today()

    attrs = %{
      organization_id: organization_id,
      snapshot_date: today,
      period_type: "daily",
      metrics: metrics
    }

    %FinancialSnapshot{}
    |> FinancialSnapshot.create_changeset(attrs)
    |> Repo.insert(
      on_conflict: {:replace, [:metrics, :updated_at]},
      conflict_target: [:organization_id, :snapshot_date, :period_type]
    )
  end

  @doc """
  Compute financial metrics from raw QuickBooks entity data.

  Takes lists of invoices and payments (as normalized maps from the connector)
  and produces a metrics map suitable for snapshot storage.
  """
  @spec compute_metrics([map()], [map()]) :: map()
  def compute_metrics(invoices, payments) do
    today = Date.utc_today()

    %{
      "revenue_total" => sum_field(invoices, :total_amount),
      "ar_aging" => compute_ar_aging(invoices, today),
      "payment_velocity_days" => compute_payment_velocity(payments),
      "open_invoices" => count_open_invoices(invoices),
      "total_invoices" => length(invoices),
      "total_payments" => length(payments),
      "computed_at" => DateTime.to_iso8601(DateTime.utc_now())
    }
  end

  @doc "List snapshots for an organization, most recent first."
  @spec list_snapshots(String.t(), keyword()) :: [FinancialSnapshot.t()]
  def list_snapshots(organization_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 30)
    period_type = Keyword.get(opts, :period_type, "daily")

    from(s in FinancialSnapshot,
      where: s.organization_id == ^organization_id,
      where: s.period_type == ^period_type,
      order_by: [desc: s.snapshot_date],
      limit: ^limit
    )
    |> Repo.all()
  end

  @doc "Get the most recent snapshot for an organization."
  @spec latest_snapshot(String.t()) :: FinancialSnapshot.t() | nil
  def latest_snapshot(organization_id) do
    from(s in FinancialSnapshot,
      where: s.organization_id == ^organization_id,
      order_by: [desc: s.snapshot_date],
      limit: 1
    )
    |> Repo.one()
  end

  # --- Private computations ---

  defp sum_field(entities, field) do
    entities
    |> Enum.map(fn e -> to_float(Map.get(e, field, 0)) end)
    |> Enum.sum()
    |> Kernel./(1)
    |> Float.round(2)
  end

  defp compute_ar_aging(invoices, today) do
    open_invoices = Enum.filter(invoices, &open_invoice?/1)

    Enum.reduce(
      open_invoices,
      %{"current" => 0.0, "30_day" => 0.0, "60_day" => 0.0, "90_plus" => 0.0},
      fn invoice, acc ->
        days_outstanding = days_since_due(invoice, today)
        balance = to_float(Map.get(invoice, :balance, 0))

        cond do
          days_outstanding <= 0 -> Map.update!(acc, "current", &(&1 + balance))
          days_outstanding <= 30 -> Map.update!(acc, "30_day", &(&1 + balance))
          days_outstanding <= 60 -> Map.update!(acc, "60_day", &(&1 + balance))
          true -> Map.update!(acc, "90_plus", &(&1 + balance))
        end
      end
    )
  end

  defp compute_payment_velocity(payments) do
    velocities =
      payments
      |> Enum.group_by(fn p -> Map.get(p, :customer_name, "Unknown") end)
      |> Enum.map(fn {customer, customer_payments} ->
        {customer, length(customer_payments)}
      end)
      |> Map.new()

    %{
      "total_payments" => length(payments),
      "by_customer" => velocities
    }
  end

  defp count_open_invoices(invoices) do
    Enum.count(invoices, &open_invoice?/1)
  end

  defp open_invoice?(%{balance: balance}) when is_number(balance), do: balance > 0
  defp open_invoice?(%{status: "Open"}), do: true
  defp open_invoice?(%{status: "Partial"}), do: true
  defp open_invoice?(_), do: false

  defp days_since_due(%{due_date: nil}, _today), do: 0

  defp days_since_due(%{due_date: due_date}, today) when is_binary(due_date) do
    case Date.from_iso8601(due_date) do
      {:ok, due} -> Date.diff(today, due)
      _ -> 0
    end
  end

  defp days_since_due(_, _), do: 0

  defp to_float(val) when is_float(val), do: val
  defp to_float(val) when is_integer(val), do: val / 1.0

  defp to_float(val) when is_binary(val) do
    case Float.parse(val) do
      {f, _} -> f
      :error -> 0.0
    end
  end

  defp to_float(_), do: 0.0
end
