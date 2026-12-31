defmodule Subscore.Integrations.QuickBooks.AnalyticsTest do
  use Subscore.DataCase, async: true

  alias Subscore.Integrations.QuickBooks.Analytics
  alias Subscore.Integrations.QuickBooks.FinancialSnapshot

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Analytics Test LLC"})
    %{org: org}
  end

  describe "compute_metrics/2" do
    test "computes metrics from invoices and payments" do
      invoices = [
        %{total_amount: 5000.0, balance: 5000.0, due_date: "2026-02-01", status: "Open"},
        %{total_amount: 3000.0, balance: 0, due_date: "2026-03-01", status: "Paid"},
        %{total_amount: 2000.0, balance: 1000.0, due_date: "2026-03-10", status: "Partial"}
      ]

      payments = [
        %{total_amount: 3000.0, customer_name: "Henderson GC"},
        %{total_amount: 1000.0, customer_name: "Henderson GC"},
        %{total_amount: 2500.0, customer_name: "ABC Construction"}
      ]

      metrics = Analytics.compute_metrics(invoices, payments)

      assert metrics["revenue_total"] == 10000.0
      assert metrics["open_invoices"] == 2
      assert metrics["total_invoices"] == 3
      assert metrics["total_payments"] == 3
      assert is_map(metrics["ar_aging"])
      assert is_map(metrics["payment_velocity_days"])
      assert metrics["computed_at"] != nil
    end

    test "handles empty data" do
      metrics = Analytics.compute_metrics([], [])

      assert metrics["revenue_total"] == 0.0
      assert metrics["open_invoices"] == 0
      assert metrics["total_invoices"] == 0
      assert metrics["total_payments"] == 0
    end

    test "computes AR aging buckets correctly" do
      today = Date.utc_today()

      invoices = [
        # Current (not yet due)
        %{
          total_amount: 1000.0,
          balance: 1000.0,
          due_date: Date.to_iso8601(Date.add(today, 5)),
          status: "Open"
        },
        # 30 day (due 15 days ago)
        %{
          total_amount: 2000.0,
          balance: 2000.0,
          due_date: Date.to_iso8601(Date.add(today, -15)),
          status: "Open"
        },
        # 60 day (due 45 days ago)
        %{
          total_amount: 3000.0,
          balance: 3000.0,
          due_date: Date.to_iso8601(Date.add(today, -45)),
          status: "Open"
        },
        # 90+ day (due 100 days ago)
        %{
          total_amount: 4000.0,
          balance: 4000.0,
          due_date: Date.to_iso8601(Date.add(today, -100)),
          status: "Open"
        }
      ]

      metrics = Analytics.compute_metrics(invoices, [])
      aging = metrics["ar_aging"]

      assert aging["current"] == 1000.0
      assert aging["30_day"] == 2000.0
      assert aging["60_day"] == 3000.0
      assert aging["90_plus"] == 4000.0
    end
  end

  describe "create_daily_snapshot/2" do
    test "creates a snapshot", %{org: org} do
      metrics = %{"revenue_total" => 50000.0, "open_invoices" => 5}

      assert {:ok, snapshot} = Analytics.create_daily_snapshot(org.id, metrics)
      assert snapshot.organization_id == org.id
      assert snapshot.period_type == "daily"
      assert snapshot.snapshot_date == Date.utc_today()
      assert snapshot.metrics["revenue_total"] == 50000.0
    end

    test "upserts on same org/date/period", %{org: org} do
      metrics_v1 = %{"revenue_total" => 50000.0}
      metrics_v2 = %{"revenue_total" => 55000.0}

      assert {:ok, _} = Analytics.create_daily_snapshot(org.id, metrics_v1)
      assert {:ok, updated} = Analytics.create_daily_snapshot(org.id, metrics_v2)

      assert updated.metrics["revenue_total"] == 55000.0
      assert Repo.aggregate(FinancialSnapshot, :count) == 1
    end
  end

  describe "list_snapshots/2" do
    test "returns snapshots ordered by date desc", %{org: org} do
      for offset <- [3, 1, 2] do
        date = Date.add(Date.utc_today(), -offset)

        %FinancialSnapshot{}
        |> FinancialSnapshot.create_changeset(%{
          organization_id: org.id,
          snapshot_date: date,
          period_type: "daily",
          metrics: %{"day" => offset}
        })
        |> Repo.insert!()
      end

      snapshots = Analytics.list_snapshots(org.id)
      dates = Enum.map(snapshots, & &1.snapshot_date)
      assert dates == Enum.sort(dates, {:desc, Date})
    end
  end

  describe "latest_snapshot/1" do
    test "returns nil when no snapshots exist", %{org: org} do
      assert nil == Analytics.latest_snapshot(org.id)
    end

    test "returns most recent snapshot", %{org: org} do
      for offset <- [2, 1] do
        date = Date.add(Date.utc_today(), -offset)

        %FinancialSnapshot{}
        |> FinancialSnapshot.create_changeset(%{
          organization_id: org.id,
          snapshot_date: date,
          period_type: "daily",
          metrics: %{"day" => offset}
        })
        |> Repo.insert!()
      end

      snapshot = Analytics.latest_snapshot(org.id)
      assert snapshot.metrics["day"] == 1
    end
  end
end
