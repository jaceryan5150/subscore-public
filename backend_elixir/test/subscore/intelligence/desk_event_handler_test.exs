defmodule Subscore.Intelligence.DeskEventHandlerTest do
  use Subscore.DataCase, async: false

  alias Subscore.Accounts
  alias Subscore.Intelligence.DeskEventHandler
  alias Subscore.Intelligence.DeskServer
  alias Subscore.Kernel.EventBus

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Event Handler Test Org"})

    # Start a DeskServer for this org (required to receive forwarded events)
    {:ok, _pid} = DeskServer.start_for_org(org.id)

    # Subscribe the test org to the global DeskEventHandler
    # (started by the application supervisor with org_ids: [])
    DeskEventHandler.subscribe_org(org.id)
    Process.sleep(50)

    %{org: org}
  end

  describe "init/1" do
    test "subscribes to configured topics for initial org_ids", %{org: org} do
      orgs = DeskEventHandler.subscribed_orgs()
      assert MapSet.member?(orgs, org.id)
    end
  end

  describe "subscribe_org/1" do
    test "dynamically subscribes to a new organization" do
      {:ok, new_org} = Accounts.create_organization(%{name: "Dynamic Org"})

      refute MapSet.member?(DeskEventHandler.subscribed_orgs(), new_org.id)

      DeskEventHandler.subscribe_org(new_org.id)
      # Give the cast time to process
      Process.sleep(50)

      assert MapSet.member?(DeskEventHandler.subscribed_orgs(), new_org.id)
    end

    test "is idempotent for already-subscribed orgs", %{org: org} do
      initial_size = MapSet.size(DeskEventHandler.subscribed_orgs())

      DeskEventHandler.subscribe_org(org.id)
      Process.sleep(50)

      assert MapSet.member?(DeskEventHandler.subscribed_orgs(), org.id)
      assert MapSet.size(DeskEventHandler.subscribed_orgs()) == initial_size
    end
  end

  describe "event routing via PubSub" do
    test "high-risk analysis creates a desk item", %{org: org} do
      topic = EventBus.org_topic(org.id, "analysis")

      event = %{
        type: :analysis_complete,
        organization_id: org.id,
        risk_score: 85,
        title: "Liquidated damages clause exceeds threshold",
        description: "Analysis completed with risk score 85/100",
        source_id: Ecto.UUID.generate(),
        metadata: %{contract_id: Ecto.UUID.generate()}
      }

      # Broadcast goes through PubSub -> DeskEventHandler -> DeskServer
      EventBus.broadcast(topic, event)
      # Allow async processing through the chain
      Process.sleep(200)

      {:ok, desk} = DeskServer.get_desk(org.id)

      assert desk.total_count == 1
      [item] = desk.items
      assert item.title == "Liquidated damages clause exceeds threshold"
      assert item.urgency_score == 85.0
      assert item.item_type == "risk_alert"
      assert item.source_type == "analysis"
    end

    test "low-risk analysis does NOT create a desk item", %{org: org} do
      topic = EventBus.org_topic(org.id, "analysis")

      event = %{
        type: :analysis_complete,
        organization_id: org.id,
        risk_score: 40,
        title: "Standard indemnification clause",
        description: "Analysis completed with risk score 40/100",
        source_id: Ecto.UUID.generate()
      }

      EventBus.broadcast(topic, event)
      Process.sleep(200)

      {:ok, desk} = DeskServer.get_desk(org.id)

      assert desk.total_count == 0
      assert desk.items == []
    end

    test "event missing organization_id is safely ignored", %{org: org} do
      topic = EventBus.org_topic(org.id, "analysis")

      # Missing organization_id — handler should log warning and skip
      event = %{
        type: :analysis_complete,
        risk_score: 95,
        title: "Orphan event"
      }

      EventBus.broadcast(topic, event)
      Process.sleep(200)

      {:ok, desk} = DeskServer.get_desk(org.id)
      assert desk.total_count == 0
    end

    test "nested payload shape is translated correctly", %{org: org} do
      topic = EventBus.org_topic(org.id, "analysis")

      # Nested payload shape (from the analysis pipeline)
      event = %{
        type: :analysis_complete,
        organization_id: org.id,
        analysis_id: Ecto.UUID.generate(),
        payload: %{
          overall_risk_score: 92,
          contract_title: "Downtown Tower HVAC"
        }
      }

      EventBus.broadcast(topic, event)
      Process.sleep(200)

      {:ok, desk} = DeskServer.get_desk(org.id)

      assert desk.total_count == 1
      [item] = desk.items
      assert item.title == "High-risk contract: Downtown Tower HVAC"
      assert item.urgency_score == 92.0
    end

    test "unrecognized event types are silently ignored", %{org: org} do
      topic = EventBus.org_topic(org.id, "substrate")

      event = %{
        type: :document_classified,
        organization_id: org.id,
        document_type: "drawing"
      }

      EventBus.broadcast(topic, event)
      Process.sleep(100)

      {:ok, desk} = DeskServer.get_desk(org.id)
      assert desk.total_count == 0
    end
  end
end
