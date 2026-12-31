defmodule Subscore.Integrations.SignalsTest do
  use Subscore.DataCase, async: true

  alias Subscore.Integrations
  alias Subscore.Substrate.SubstrateEvent

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Signals Test LLC"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "signals-test-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, connection} =
      Integrations.create_connection(%{
        organization_id: org.id,
        provider: "google",
        connected_by_user_id: user.id
      })

    %{org: org, user: user, connection: connection}
  end

  defp insert_event(org_id, connection_id, type, minutes_ago \\ 0) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    created = NaiveDateTime.add(now, -minutes_ago * 60, :second)

    %{
      id: Ecto.UUID.generate(),
      organization_id: org_id,
      type: type,
      source: "system",
      entity_type: "integration_connection",
      entity_id: connection_id,
      data: %{},
      created_at: created
    }
    |> then(fn attrs ->
      {1, _} = Repo.insert_all(SubstrateEvent, [attrs])
      attrs
    end)
  end

  describe "list_signals/3" do
    test "returns signals for a connection", %{org: org, connection: conn} do
      insert_event(org.id, conn.id, "integration.sync_started")
      insert_event(org.id, conn.id, "integration.sync_completed")

      result = Integrations.list_signals(org.id, conn.id)
      assert result.total == 2
      assert length(result.signals) == 2
      assert result.page == 1
      assert result.per_page == 50
    end

    test "excludes non-integration events", %{org: org, connection: conn} do
      insert_event(org.id, conn.id, "integration.sync_started")

      # Insert a non-integration event with same entity_id
      Repo.insert_all(SubstrateEvent, [
        %{
          id: Ecto.UUID.generate(),
          organization_id: org.id,
          type: "document.uploaded",
          source: "api",
          entity_type: "document",
          entity_id: conn.id,
          data: %{},
          created_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        }
      ])

      result = Integrations.list_signals(org.id, conn.id)
      assert result.total == 1
    end

    test "filters by type prefix", %{org: org, connection: conn} do
      insert_event(org.id, conn.id, "integration.sync_started")
      insert_event(org.id, conn.id, "integration.sync_completed")
      insert_event(org.id, conn.id, "integration.email.received")

      result = Integrations.list_signals(org.id, conn.id, type: "integration.sync")
      assert result.total == 2

      result = Integrations.list_signals(org.id, conn.id, type: "integration.email")
      assert result.total == 1
    end

    test "filters by since datetime", %{org: org, connection: conn} do
      insert_event(org.id, conn.id, "integration.sync_started", 120)
      insert_event(org.id, conn.id, "integration.sync_completed", 30)

      since =
        NaiveDateTime.utc_now()
        |> NaiveDateTime.add(-60 * 60, :second)
        |> NaiveDateTime.to_iso8601()

      result = Integrations.list_signals(org.id, conn.id, since: since)
      assert result.total == 1
    end

    test "paginates results", %{org: org, connection: conn} do
      for i <- 1..5, do: insert_event(org.id, conn.id, "integration.sync_started", i)

      result = Integrations.list_signals(org.id, conn.id, page: 1, per_page: 2)
      assert length(result.signals) == 2
      assert result.total == 5
      assert result.page == 1

      result = Integrations.list_signals(org.id, conn.id, page: 3, per_page: 2)
      assert length(result.signals) == 1
    end

    test "caps per_page at 100", %{org: org, connection: conn} do
      result = Integrations.list_signals(org.id, conn.id, per_page: 200)
      assert result.per_page == 100
    end

    test "isolates by organization", %{org: org, connection: conn} do
      {:ok, other_org} = Subscore.Accounts.create_organization(%{name: "Other Org"})
      insert_event(org.id, conn.id, "integration.sync_started")

      result = Integrations.list_signals(other_org.id, conn.id)
      assert result.total == 0
    end
  end
end
