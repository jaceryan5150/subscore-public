defmodule Subscore.Intelligence.DeskServerTest do
  use Subscore.DataCase, async: false

  alias Subscore.Accounts
  alias Subscore.Intelligence
  alias Subscore.Intelligence.DeskServer

  setup do
    # Create org so foreign key constraints are satisfied
    {:ok, org} = Accounts.create_organization(%{name: "Desk Test Org"})

    # Start a DeskServer for this org
    {:ok, pid} = DeskServer.start_for_org(org.id)

    %{org: org, pid: pid}
  end

  describe "get_desk/1" do
    test "returns empty desk for new org", %{org: org} do
      {:ok, desk} = DeskServer.get_desk(org.id)

      assert desk.items == []
      assert desk.total_count == 0
    end

    test "returns items ordered by urgency (highest first)", %{org: org} do
      # Create two items with different urgency scores
      {:ok, _low} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Low urgency item",
          urgency_score: 30.0,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })

      {:ok, _high} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "High urgency item",
          urgency_score: 90.0,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })

      # Refresh to pick up new items
      DeskServer.refresh(org.id)
      # Give the async cast time to process
      Process.sleep(50)

      {:ok, desk} = DeskServer.get_desk(org.id)

      assert length(desk.items) == 2
      assert desk.total_count == 2

      [first, second] = desk.items
      assert first.title == "High urgency item"
      assert second.title == "Low urgency item"
      assert first.urgency_score >= second.urgency_score
    end
  end

  describe "dismiss/2" do
    test "removes item and decrements count", %{org: org} do
      {:ok, item} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Dismissable item",
          urgency_score: 50.0,
          item_type: "risk_alert",
          source_type: "analysis",
          source_id: Ecto.UUID.generate()
        })

      # Refresh cache to include the new item
      DeskServer.refresh(org.id)
      Process.sleep(50)

      {:ok, desk_before} = DeskServer.get_desk(org.id)
      assert desk_before.total_count == 1

      # Dismiss the item
      assert :ok = DeskServer.dismiss(org.id, item.id)

      {:ok, desk_after} = DeskServer.get_desk(org.id)
      assert desk_after.total_count == 0
      assert desk_after.items == []
    end
  end

  describe "handle_event/2" do
    test "creates desk item for high-risk analysis (score >= 70)", %{org: org} do
      event = %{
        type: :analysis_complete,
        risk_score: 85,
        title: "High-risk contract clause",
        description: "Liquidated damages clause with severe penalties",
        source_id: Ecto.UUID.generate(),
        metadata: %{contract_id: Ecto.UUID.generate()}
      }

      DeskServer.handle_event(org.id, event)
      # Give the async cast time to process
      Process.sleep(100)

      {:ok, desk} = DeskServer.get_desk(org.id)

      assert desk.total_count == 1
      [item] = desk.items
      assert item.title == "High-risk contract clause"
      assert item.urgency_score == 85.0
      assert item.item_type == "risk_alert"
      assert item.source_type == "analysis"
    end

    test "does NOT create item for low-risk analysis (score < 70)", %{org: org} do
      event = %{
        type: :analysis_complete,
        risk_score: 40,
        title: "Low-risk contract",
        source_id: Ecto.UUID.generate()
      }

      DeskServer.handle_event(org.id, event)
      # Give the async cast time to process
      Process.sleep(100)

      {:ok, desk} = DeskServer.get_desk(org.id)

      assert desk.total_count == 0
      assert desk.items == []
    end
  end
end
