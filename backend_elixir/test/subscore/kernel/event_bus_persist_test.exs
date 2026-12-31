defmodule Subscore.Kernel.EventBusPersistTest do
  use Subscore.DataCase, async: true

  alias Subscore.Kernel.EventBus

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "EventBus Test"})
    %{org: org}
  end

  test "persist_and_broadcast saves event and broadcasts", %{org: org} do
    topic = EventBus.org_topic(org.id, "contracts")
    EventBus.subscribe(topic)

    event = %{
      type: "analysis.completed",
      source: "pipeline",
      entity_type: "analysis",
      entity_id: "a123",
      data: %{risk_score: 78, risk_level: "high"}
    }

    {:ok, saved_event} = EventBus.persist_and_broadcast(org.id, "contracts", event)

    assert saved_event.type == "analysis.completed"
    assert saved_event.organization_id == org.id

    # Should also receive PubSub broadcast
    assert_receive %{type: "analysis.completed", entity_id: "a123"}, 1000
  end
end
