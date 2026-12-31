defmodule SubscoreWeb.IntegrationControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts
  alias Subscore.Integrations

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Integration Ctrl Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "integ-ctrl-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  defp setup_other_org(_context) do
    {:ok, other_org} = Accounts.create_organization(%{name: "Other Org LLC"})

    {:ok, other_user} =
      Accounts.create_user(%{
        email: "other-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: other_org.id
      })

    {:ok, other_token, _} = Subscore.AuthHelper.encode_and_sign(other_user)

    other_conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{other_token}")

    %{other_org: other_org, other_user: other_user, other_conn: other_conn}
  end

  # --- GET /api/integrations ---

  describe "GET /api/integrations" do
    test "returns empty list when no connections", %{conn: conn} do
      conn = get(conn, ~p"/api/integrations")
      assert %{"connections" => []} = json_response(conn, 200)
    end

    test "returns connections for the organization", %{conn: conn, org: org, user: user} do
      {:ok, _} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      conn = get(conn, ~p"/api/integrations")
      response = json_response(conn, 200)

      assert [connection] = response["connections"]
      assert connection["provider"] == "google"
      assert connection["status"] == "pending"
    end

    test "isolates connections by organization", %{conn: conn, org: org, user: user} do
      %{other_conn: other_conn, other_org: other_org, other_user: other_user} =
        setup_other_org(%{})

      {:ok, _} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id
        })

      {:ok, _} =
        Integrations.create_connection(%{
          organization_id: other_org.id,
          provider: "quickbooks",
          connected_by_user_id: other_user.id
        })

      # Org A sees only google
      response = conn |> get(~p"/api/integrations") |> json_response(200)
      assert length(response["connections"]) == 1
      assert hd(response["connections"])["provider"] == "google"

      # Org B sees only quickbooks
      other_response = other_conn |> get(~p"/api/integrations") |> json_response(200)
      assert length(other_response["connections"]) == 1
      assert hd(other_response["connections"])["provider"] == "quickbooks"
    end
  end

  # --- POST /api/integrations/:provider/connect ---

  describe "POST /api/integrations/:provider/connect" do
    test "creates a new connection", %{conn: conn} do
      conn =
        post(conn, ~p"/api/integrations/google/connect", %{
          scopes: ["gmail.readonly", "calendar.readonly"]
        })

      response = json_response(conn, 201)
      assert response["connection"]["provider"] == "google"
      assert response["connection"]["status"] == "pending"
    end

    test "returns 422 for invalid provider", %{conn: conn} do
      conn = post(conn, ~p"/api/integrations/slack/connect", %{})
      assert %{"errors" => errors} = json_response(conn, 422)
      assert errors["provider"] != nil
    end

    test "auto-injects organization_id and user_id from auth", %{conn: conn, org: org} do
      conn = post(conn, ~p"/api/integrations/quickbooks/connect", %{})
      response = json_response(conn, 201)

      # Verify the connection was created for the right org
      connection_id = response["connection"]["id"]
      connection = Integrations.get_connection(org.id, connection_id)
      assert connection != nil
      assert connection.organization_id == org.id
    end
  end

  # --- DELETE /api/integrations/:connection_id ---

  describe "DELETE /api/integrations/:connection_id" do
    test "disconnects an existing connection", %{conn: conn, org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id,
          status: "active"
        })

      conn = delete(conn, ~p"/api/integrations/#{connection.id}")
      assert %{"status" => "disconnected"} = json_response(conn, 200)

      # Verify the connection is revoked (get_connection returns it, but status is revoked)
      revoked = Integrations.get_connection(org.id, connection.id)
      assert revoked.status == "revoked"
    end

    test "returns 404 for nonexistent connection", %{conn: conn} do
      conn = delete(conn, ~p"/api/integrations/#{Ecto.UUID.generate()}")
      assert %{"error" => "Connection not found"} = json_response(conn, 404)
    end

    test "returns 404 for connection in another org", %{conn: conn, user: _user} do
      %{other_org: other_org, other_user: other_user} = setup_other_org(%{})

      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: other_org.id,
          provider: "google",
          connected_by_user_id: other_user.id
        })

      # Org A tries to disconnect Org B's connection
      conn = delete(conn, ~p"/api/integrations/#{connection.id}")
      assert %{"error" => "Connection not found"} = json_response(conn, 404)
    end
  end

  # --- GET /api/integrations/:connection_id/status ---

  describe "GET /api/integrations/:connection_id/status" do
    test "returns connection status with sync states", %{conn: conn, org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id,
          status: "active"
        })

      # Create a sync state
      {:ok, _} = Integrations.get_or_create_sync_state(connection.id, "emails")

      conn = get(conn, ~p"/api/integrations/#{connection.id}/status")
      response = json_response(conn, 200)

      assert response["connection"]["provider"] == "google"
      assert response["connection"]["status"] == "active"
      assert length(response["sync_states"]) == 1
      assert hd(response["sync_states"])["resource_type"] == "emails"
    end

    test "returns 404 for nonexistent connection", %{conn: conn} do
      conn = get(conn, ~p"/api/integrations/#{Ecto.UUID.generate()}/status")
      assert %{"error" => "Connection not found"} = json_response(conn, 404)
    end
  end

  # --- POST /api/integrations/:connection_id/sync ---

  describe "POST /api/integrations/:connection_id/sync" do
    test "returns 404 for nonexistent connection", %{conn: conn} do
      conn = post(conn, ~p"/api/integrations/#{Ecto.UUID.generate()}/sync")
      assert %{"error" => "Connection not found"} = json_response(conn, 404)
    end

    test "returns 422 for non-active connection", %{conn: conn, org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id,
          status: "pending"
        })

      conn = post(conn, ~p"/api/integrations/#{connection.id}/sync")
      response = json_response(conn, 422)
      assert response["error"] == "Connection is not active"
    end
  end
end
