defmodule Subscore.Intelligence.IntegrationTest do
  @moduledoc """
  End-to-end test of the intelligence surface:
  1. Signal collection → buffer → flush → database
  2. Insight generation → desk item creation
  3. Conversation with grounded context
  4. Domain event → desk item auto-creation
  """
  use Subscore.DataCase, async: false

  alias Subscore.Intelligence
  alias Subscore.Intelligence.{SignalCollector, DeskServer, InsightEngine, ContextBuilder}

  setup do
    # Allow the global SignalCollector process to use our sandbox connection
    Ecto.Adapters.SQL.Sandbox.allow(
      Subscore.Repo,
      self(),
      Process.whereis(SignalCollector)
    )

    # Flush any stale signals (now that sandbox allows the write)
    SignalCollector.flush()

    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Integration Test Org"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "integration-#{System.unique_integer([:positive])}@test.com",
        password: "password123456",
        organization_id: org.id
      })

    # Start DeskServer for this org (uses shared sandbox connection via async: false)
    {:ok, _pid} = DeskServer.start_for_org(org.id)

    %{org: org, user: user}
  end

  test "full signal → insight → desk → context flow", %{org: org, user: user} do
    # 1. Record behavioral signals
    for _ <- 1..5 do
      SignalCollector.record(%{
        organization_id: org.id,
        user_id: user.id,
        signal_type: "card_clicked",
        entity_type: "contract",
        entity_id: Ecto.UUID.generate()
      })
    end

    # Give async casts time to process
    Process.sleep(50)
    assert SignalCollector.buffer_size() >= 5

    # 2. Flush signals to database
    count = SignalCollector.flush()
    assert count >= 5
    assert SignalCollector.buffer_size() == 0

    # 3. Create desk items that trigger risk pattern detection
    #    RiskPatternGenerator needs >= 3 items with urgency_score >= 70.0
    for i <- 1..3 do
      {:ok, _} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "High risk item #{i}",
          urgency_score: 80.0 + i,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })
    end

    # Refresh DeskServer cache to pick up newly created items
    DeskServer.refresh(org.id)
    Process.sleep(50)

    # 4. Run risk pattern generator — should detect concentration
    {:ok, insights} = InsightEngine.run_generator(:risk_pattern, org.id)
    assert length(insights) >= 1

    [insight | _] = insights
    assert insight.insight_type == "pattern_detected"
    assert insight.confidence > 0

    # 5. Verify desk has items
    {:ok, desk} = DeskServer.get_desk(org.id)
    assert desk.total_count >= 3

    # 6. Build conversation context — should include desk items in system prompt
    {:ok, context} = ContextBuilder.build(org.id)
    assert String.contains?(context.system_prompt, "URGENT ITEMS")
    assert is_list(context.grounding_data)

    # 7. Dismiss a desk item and verify count decrements
    [item | _] = desk.items
    :ok = DeskServer.dismiss(org.id, item.id)
    {:ok, updated_desk} = DeskServer.get_desk(org.id)
    assert updated_desk.total_count == desk.total_count - 1
  end

  test "domain event creates desk item automatically", %{org: org} do
    analysis_id = Ecto.UUID.generate()

    DeskServer.handle_event(org.id, %{
      type: :analysis_complete,
      risk_score: 88,
      source_id: analysis_id,
      title: "High-risk contract: Henderson GC Subcontract",
      description: "Analysis completed with risk score 88/100"
    })

    # handle_event is a cast — give it time to process
    Process.sleep(150)

    {:ok, desk} = DeskServer.get_desk(org.id)

    assert Enum.any?(desk.items, fn item ->
             item.source_id == analysis_id
           end)

    # Verify the auto-created item has correct attributes
    event_item = Enum.find(desk.items, fn item -> item.source_id == analysis_id end)
    assert event_item.title == "High-risk contract: Henderson GC Subcontract"
    assert event_item.urgency_score == 88.0
    assert event_item.item_type == "risk_alert"
    assert event_item.source_type == "analysis"
  end
end
