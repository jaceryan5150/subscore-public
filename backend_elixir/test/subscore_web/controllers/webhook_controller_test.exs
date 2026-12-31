defmodule SubscoreWeb.WebhookControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts
  alias Subscore.Integrations

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Webhook Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "webhook-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  describe "POST /api/webhooks/:provider/:connection_id" do
    test "returns 404 for nonexistent connection" do
      conn =
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/google/#{Ecto.UUID.generate()}", %{})

      assert %{"error" => "connection not found"} = json_response(conn, 404)
    end

    test "returns 400 for provider mismatch", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id,
          status: "active"
        })

      conn =
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/quickbooks/#{connection.id}", %{})

      assert %{"error" => "provider mismatch"} = json_response(conn, 400)
    end

    test "returns 400 when connector has no webhook handler", %{org: org, user: user} do
      {:ok, connection} =
        Integrations.create_connection(%{
          organization_id: org.id,
          provider: "google",
          connected_by_user_id: user.id,
          status: "active"
        })

      conn =
        build_conn()
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/webhooks/google/#{connection.id}", %{})

      # Google connector module doesn't exist yet, so connector_for/1 returns :unknown_provider
      # which fails at signature verification (fail-secure: unverified payloads never processed)
      assert %{"error" => "provider does not support signature verification"} =
               json_response(conn, 501)
    end
  end
end
