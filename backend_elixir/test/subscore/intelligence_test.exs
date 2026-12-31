defmodule Subscore.IntelligenceTest do
  use Subscore.DataCase, async: true

  alias Subscore.Intelligence

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Intel Test Org"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "intel-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  describe "desk items" do
    test "create and list desk items ordered by urgency", %{org: org} do
      {:ok, _low} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Low priority",
          urgency_score: 30.0,
          item_type: "deadline_approaching",
          source_type: "contract",
          source_id: "c1"
        })

      {:ok, _high} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "High priority",
          urgency_score: 90.0,
          item_type: "risk_alert",
          source_type: "clause",
          source_id: "cl1"
        })

      items = Intelligence.list_desk_items(org.id)
      assert length(items) == 2
      assert hd(items).title == "High priority"
    end

    test "list respects limit", %{org: org} do
      for i <- 1..8 do
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Item #{i}",
          urgency_score: i * 10.0,
          item_type: "risk_alert",
          source_type: "contract",
          source_id: "c#{i}"
        })
      end

      items = Intelligence.list_desk_items(org.id, limit: 5)
      assert length(items) == 5
    end

    test "dismiss a desk item", %{org: org} do
      {:ok, item} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "To dismiss",
          urgency_score: 50.0,
          item_type: "risk_alert",
          source_type: "contract",
          source_id: "c1"
        })

      {:ok, dismissed} = Intelligence.dismiss_desk_item(item.id)
      assert dismissed.status == "dismissed"
      assert dismissed.dismissed_at != nil

      # Dismissed items don't appear in list
      assert Intelligence.list_desk_items(org.id) == []
    end

    test "count active desk items", %{org: org} do
      for i <- 1..3 do
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Item #{i}",
          urgency_score: i * 10.0,
          item_type: "risk_alert",
          source_type: "contract",
          source_id: "c#{i}"
        })
      end

      assert Intelligence.count_active_desk_items(org.id) == 3
    end

    test "multi-tenant isolation", %{org: org} do
      {:ok, org2} = Subscore.Accounts.create_organization(%{name: "Other Org"})

      Intelligence.create_desk_item(%{
        organization_id: org.id,
        title: "Org 1 item",
        urgency_score: 50.0,
        item_type: "risk_alert",
        source_type: "contract",
        source_id: "c1"
      })

      assert Intelligence.list_desk_items(org2.id) == []
    end
  end

  describe "proactive insights" do
    test "create and get latest insight", %{org: org} do
      {:ok, _old} =
        Intelligence.create_insight(%{
          organization_id: org.id,
          insight_type: "pattern_detected",
          title: "Old pattern",
          description: "Detected earlier",
          confidence: 0.85
        })

      {:ok, _new} =
        Intelligence.create_insight(%{
          organization_id: org.id,
          insight_type: "deadline_reminder",
          title: "Bid due Thursday",
          description: "Riverside bid deadline is approaching",
          confidence: 1.0
        })

      latest = Intelligence.get_latest_insight(org.id)
      assert latest.title == "Bid due Thursday"
    end
  end

  describe "behavioral signals" do
    test "batch insert signals", %{org: org, user: user} do
      signals = [
        %{
          organization_id: org.id,
          user_id: user.id,
          signal_type: "card_clicked",
          entity_type: "contract",
          entity_id: "c1"
        },
        %{
          organization_id: org.id,
          user_id: user.id,
          signal_type: "detail_viewed",
          entity_type: "clause",
          entity_id: "cl1"
        }
      ]

      {count, _} = Intelligence.record_signals(signals)
      assert count == 2
    end
  end

  describe "user preferences" do
    test "set and get preferences", %{org: org, user: user} do
      {:ok, _pref} =
        Intelligence.set_preference(%{
          organization_id: org.id,
          user_id: user.id,
          preference_key: "desk_sort",
          preference_value: %{"primary" => "risk", "secondary" => "deadline"},
          source: "manual"
        })

      prefs = Intelligence.get_preferences(user.id)
      assert length(prefs) == 1
      assert hd(prefs).preference_key == "desk_sort"
    end

    test "upsert overwrites existing preference", %{org: org, user: user} do
      attrs = %{
        organization_id: org.id,
        user_id: user.id,
        preference_key: "desk_sort",
        preference_value: %{"primary" => "risk"},
        source: "system"
      }

      {:ok, _} = Intelligence.set_preference(attrs)

      {:ok, _} =
        Intelligence.set_preference(%{attrs | preference_value: %{"primary" => "deadline"}})

      prefs = Intelligence.get_preferences(user.id)
      assert length(prefs) == 1
      assert hd(prefs).preference_value == %{"primary" => "deadline"}
    end
  end
end
