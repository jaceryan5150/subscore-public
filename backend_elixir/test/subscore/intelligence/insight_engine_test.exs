defmodule Subscore.Intelligence.InsightEngineTest do
  use Subscore.DataCase, async: false

  alias Subscore.Accounts
  alias Subscore.Estimating
  alias Subscore.Intelligence
  alias Subscore.Intelligence.InsightEngine
  alias Subscore.Intelligence.Generators.{DeadlineGenerator, RiskPatternGenerator}

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "InsightEngine Test Org"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "insight-engine-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  describe "DeadlineGenerator.run/1" do
    test "creates insight for estimate with bid_due_date within 7 days", %{org: org, user: user} do
      due_date = Date.add(Date.utc_today(), 3)

      {:ok, estimate} =
        Estimating.create_estimate(%{
          name: "Riverside HVAC",
          organization_id: org.id,
          created_by_user_id: user.id,
          status: "in_progress",
          bid_due_date: due_date
        })

      {:ok, insights} = DeadlineGenerator.run(org.id)

      assert length(insights) == 1
      [insight] = insights
      assert insight.insight_type == "deadline_reminder"
      assert insight.title =~ "3 days"
      assert insight.title =~ "Riverside HVAC"
      assert insight.source_id == estimate.id
      assert insight.confidence == 1.0
      assert insight.metadata["days_until"] == 3
    end

    test "returns empty for no upcoming deadlines", %{org: org, user: user} do
      # Estimate with no bid_due_date
      {:ok, _} =
        Estimating.create_estimate(%{
          name: "No deadline estimate",
          organization_id: org.id,
          created_by_user_id: user.id,
          status: "in_progress"
        })

      # Estimate with bid_due_date far in the future
      {:ok, _} =
        Estimating.create_estimate(%{
          name: "Far future estimate",
          organization_id: org.id,
          created_by_user_id: user.id,
          status: "in_progress",
          bid_due_date: Date.add(Date.utc_today(), 30)
        })

      {:ok, insights} = DeadlineGenerator.run(org.id)
      assert insights == []
    end

    test "skips estimate that already has a reminder", %{org: org, user: user} do
      due_date = Date.add(Date.utc_today(), 2)

      {:ok, estimate} =
        Estimating.create_estimate(%{
          name: "Already reminded",
          organization_id: org.id,
          created_by_user_id: user.id,
          status: "in_progress",
          bid_due_date: due_date
        })

      # Pre-create a reminder for this estimate
      {:ok, _} =
        Intelligence.create_insight(%{
          organization_id: org.id,
          insight_type: "deadline_reminder",
          title: "Existing reminder",
          description: "Already exists",
          confidence: 1.0,
          source_type: "estimate",
          source_id: estimate.id
        })

      {:ok, insights} = DeadlineGenerator.run(org.id)
      assert insights == []
    end
  end

  describe "RiskPatternGenerator.run/1" do
    test "detects high-risk concentration (3+ items with urgency >= 70)", %{org: org} do
      for i <- 1..4 do
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "High risk item #{i}",
          urgency_score: 75.0 + i,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })
      end

      {:ok, insights} = RiskPatternGenerator.run(org.id)

      assert length(insights) == 1
      [insight] = insights
      assert insight.insight_type == "pattern_detected"
      assert insight.title =~ "4 high-risk items"
      assert insight.metadata["high_risk_count"] == 4
    end

    test "returns empty when fewer than 3 high-risk items", %{org: org} do
      for i <- 1..2 do
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Item #{i}",
          urgency_score: 80.0,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })
      end

      {:ok, insights} = RiskPatternGenerator.run(org.id)
      assert insights == []
    end

    test "ignores items with urgency below threshold", %{org: org} do
      # 2 high + 3 low = not enough high-risk
      for i <- 1..2 do
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "High #{i}",
          urgency_score: 80.0,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })
      end

      for i <- 1..3 do
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Low #{i}",
          urgency_score: 30.0,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })
      end

      {:ok, insights} = RiskPatternGenerator.run(org.id)
      assert insights == []
    end
  end

  describe "InsightEngine.list_generators/0" do
    test "returns available generators" do
      generators = InsightEngine.list_generators()

      assert length(generators) == 2
      names = Enum.map(generators, & &1.name)
      assert :deadline in names
      assert :risk_pattern in names
    end
  end

  describe "InsightEngine.run_generator/2" do
    test "runs deadline generator manually", %{org: org, user: user} do
      due_date = Date.add(Date.utc_today(), 5)

      {:ok, _} =
        Estimating.create_estimate(%{
          name: "Manual run test",
          organization_id: org.id,
          created_by_user_id: user.id,
          status: "in_progress",
          bid_due_date: due_date
        })

      {:ok, insights} = InsightEngine.run_generator(:deadline, org.id)
      assert length(insights) == 1
    end

    test "returns error for unknown generator", %{org: org} do
      assert {:error, :unknown_generator} = InsightEngine.run_generator(:nonexistent, org.id)
    end
  end
end
