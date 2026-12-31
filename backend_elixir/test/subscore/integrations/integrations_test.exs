defmodule Subscore.IntegrationsTest do
  use Subscore.DataCase, async: true

  alias Subscore.Integrations
  alias Subscore.Integrations.{IntegrationConnection, OAuthToken, SyncState}

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Integration Test LLC"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "integration-test-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  # --- IntegrationConnection Schema ---

  describe "IntegrationConnection.create_changeset/2" do
    test "valid changeset with required fields", %{org: org, user: user} do
      attrs = %{
        organization_id: org.id,
        provider: "google",
        connected_by_user_id: user.id
      }

      changeset = IntegrationConnection.create_changeset(%IntegrationConnection{}, attrs)
      assert changeset.valid?
    end

    test "invalid without organization_id" do
      changeset =
        IntegrationConnection.create_changeset(%IntegrationConnection{}, %{provider: "google"})

      refute changeset.valid?
      assert %{organization_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "invalid without provider", %{org: org} do
      changeset =
        IntegrationConnection.create_changeset(%IntegrationConnection{}, %{
          organization_id: org.id
        })

      refute changeset.valid?
      assert %{provider: ["can't be blank"]} = errors_on(changeset)
    end

    test "invalid with unknown provider", %{org: org} do
      changeset =
        IntegrationConnection.create_changeset(%IntegrationConnection{}, %{
          organization_id: org.id,
          provider: "slack"
        })

      refute changeset.valid?
      assert %{provider: ["is invalid"]} = errors_on(changeset)
    end

    test "invalid with unknown status", %{org: org} do
      changeset =
        IntegrationConnection.create_changeset(%IntegrationConnection{}, %{
          organization_id: org.id,
          provider: "google",
          status: "invalid_status"
        })

      refute changeset.valid?
      assert %{status: ["is invalid"]} = errors_on(changeset)
    end

    test "defaults status to pending", %{org: org} do
      changeset =
        IntegrationConnection.create_changeset(%IntegrationConnection{}, %{
          organization_id: org.id,
          provider: "google"
        })

      assert Ecto.Changeset.get_field(changeset, :status) == "pending"
    end
  end

  # --- Context: Integration Connections ---

  describe "create_connection/1" do
    test "creates a connection with valid attrs", %{org: org, user: user} do
      assert {:ok, connection} =
               Integrations.create_connection(%{
                 organization_id: org.id,
                 provider: "google",
                 connected_by_user_id: user.id,
                 scopes: ["gmail.readonly", "calendar.readonly"]
               })

      assert connection.provider == "google"
      assert connection.status == "pending"
      assert connection.scopes == ["gmail.readonly", "calendar.readonly"]
      assert connection.organization_id == org.id
    end

    test "fails with invalid provider", %{org: org} do
      assert {:error, changeset} =
               Integrations.create_connection(%{
                 organization_id: org.id,
                 provider: "invalid"
               })

      assert %{provider: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "list_connections/1" do
    test "returns connections scoped by org_id", %{org: org, user: user} do
      {:ok, _} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      assert [connection] = Integrations.list_connections(org.id)
      assert connection.provider == "google"
    end

    test "excludes revoked connections", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      Integrations.update_connection(connection, %{status: "revoked"})

      assert [] = Integrations.list_connections(org.id)
    end

    test "isolates by organization", %{org: org, user: user} do
      {:ok, other_org} =
        Subscore.Accounts.create_organization(%{name: "Other Org"})

      {:ok, _} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      assert [] = Integrations.list_connections(other_org.id)
      assert [_] = Integrations.list_connections(org.id)
    end
  end

  describe "get_connection/2" do
    test "returns connection scoped by org", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      assert found = Integrations.get_connection(org.id, connection.id)
      assert found.id == connection.id
    end

    test "returns nil for wrong org", %{org: org, user: user} do
      {:ok, other_org} =
        Subscore.Accounts.create_organization(%{name: "Other Org"})

      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      assert nil == Integrations.get_connection(other_org.id, connection.id)
    end
  end

  describe "get_active_connection/1" do
    test "returns active connection", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      {:ok, _} = Integrations.update_connection(connection, %{status: "active"})

      assert {:ok, found} = Integrations.get_active_connection(connection.id)
      assert found.id == connection.id
    end

    test "returns error for non-active connection", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      assert {:error, :not_found} = Integrations.get_active_connection(connection.id)
    end

    test "returns error for nonexistent id" do
      assert {:error, :not_found} = Integrations.get_active_connection(Ecto.UUID.generate())
    end
  end

  describe "disconnect/1" do
    test "revokes connection and deletes tokens and sync states", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id,
          status: "active"
        })

      # Create a token
      {:ok, _token} =
        Integrations.upsert_oauth_token(%{
          connection_id: connection.id,
          access_token_encrypted: <<1, 2, 3>>,
          token_type: "Bearer"
        })

      # Create a sync state
      {:ok, _sync_state} =
        Integrations.get_or_create_sync_state(connection.id, "emails")

      # Disconnect
      assert {:ok, revoked} = Integrations.disconnect(connection)
      assert revoked.status == "revoked"

      # Tokens and sync states should be deleted
      assert Repo.all(from t in OAuthToken, where: t.connection_id == ^connection.id) == []
      assert Repo.all(from s in SyncState, where: s.connection_id == ^connection.id) == []
    end
  end

  # --- OAuth Tokens ---

  describe "upsert_oauth_token/1" do
    test "creates a new token", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      assert {:ok, token} =
               Integrations.upsert_oauth_token(%{
                 connection_id: connection.id,
                 access_token_encrypted: <<1, 2, 3>>,
                 token_type: "Bearer",
                 expires_at: DateTime.add(DateTime.utc_now(), 3600, :second)
               })

      assert token.connection_id == connection.id
      assert token.token_type == "Bearer"
    end

    test "updates existing token for same connection", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      {:ok, _first} =
        Integrations.upsert_oauth_token(%{
          connection_id: connection.id,
          access_token_encrypted: <<1, 2, 3>>,
          token_type: "Bearer"
        })

      {:ok, second} =
        Integrations.upsert_oauth_token(%{
          connection_id: connection.id,
          access_token_encrypted: <<4, 5, 6>>,
          token_type: "Bearer"
        })

      assert second.access_token_encrypted == <<4, 5, 6>>
      assert Repo.aggregate(OAuthToken, :count) == 1
    end
  end

  # --- Sync States ---

  describe "get_or_create_sync_state/2" do
    test "creates sync state if none exists", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      assert {:ok, sync_state} =
               Integrations.get_or_create_sync_state(connection.id, "emails")

      assert sync_state.resource_type == "emails"
      assert sync_state.status == "idle"
    end

    test "returns existing sync state", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      {:ok, first} = Integrations.get_or_create_sync_state(connection.id, "emails")
      {:ok, second} = Integrations.get_or_create_sync_state(connection.id, "emails")

      assert first.id == second.id
    end
  end

  describe "mark_syncing/1" do
    test "transitions sync state to syncing", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      {:ok, sync_state} = Integrations.get_or_create_sync_state(connection.id, "emails")
      assert {:ok, updated} = Integrations.mark_syncing(sync_state)
      assert updated.status == "syncing"
    end
  end

  describe "mark_sync_completed/2" do
    test "transitions to idle with cursor and increments count", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      {:ok, sync_state} = Integrations.get_or_create_sync_state(connection.id, "emails")
      cursor = %{"historyId" => "12345"}

      assert {:ok, updated} = Integrations.mark_sync_completed(sync_state, cursor)
      assert updated.status == "idle"
      assert updated.sync_cursor == cursor
      assert updated.sync_count == 1
      assert updated.last_sync_at != nil
      assert updated.error_info == nil
    end
  end

  describe "mark_sync_failed/2" do
    test "transitions to error with error info", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      {:ok, sync_state} = Integrations.get_or_create_sync_state(connection.id, "emails")

      assert {:ok, updated} = Integrations.mark_sync_failed(sync_state, :timeout)
      assert updated.status == "error"
      assert updated.error_info["error"] == ":timeout"
    end
  end
end
