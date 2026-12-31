defmodule SubscoreWeb.DeskControllerTest do
  # async: false because DeskServer is a per-org named GenServer via Registry
  use SubscoreWeb.ConnCase, async: false

  alias Subscore.{Accounts, Intelligence}
  alias Subscore.Intelligence.DeskServer

  setup %{conn: conn} do
    {:ok, org} = Accounts.create_organization(%{name: "Desk Test"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "desk-test-#{System.unique_integer([:positive])}@test.com",
        password: "password123456",
        organization_id: org.id
      })

    {:ok, token, _claims} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      conn
      |> put_req_header("authorization", "Bearer #{token}")
      |> put_req_header("content-type", "application/json")

    {:ok, _pid} = DeskServer.start_for_org(org.id)

    # Allow the DeskServer process to use our sandbox connection
    [{pid, _}] = Registry.lookup(Subscore.Intelligence.DeskRegistry, org.id)
    Ecto.Adapters.SQL.Sandbox.allow(Subscore.Repo, self(), pid)

    %{conn: conn, org: org, user: user}
  end

  describe "GET /api/desk" do
    test "returns empty desk for new org", %{conn: conn} do
      conn = get(conn, ~p"/api/desk")
      response = json_response(conn, 200)

      assert response["items"] == []
      assert response["total_count"] == 0
    end

    test "returns desk items ordered by urgency", %{conn: conn, org: org} do
      {:ok, _low} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Low urgency item",
          urgency_score: 25.0,
          item_type: "deadline_approaching",
          source_type: "contract",
          source_id: "c1"
        })

      {:ok, _high} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "High urgency item",
          urgency_score: 85.0,
          item_type: "risk_alert",
          source_type: "clause",
          source_id: "cl1"
        })

      # Refresh DeskServer cache so it picks up the new items
      DeskServer.refresh(org.id)
      # Give the async cast time to process
      Process.sleep(50)

      conn = get(conn, ~p"/api/desk")
      response = json_response(conn, 200)

      assert length(response["items"]) == 2
      assert response["total_count"] == 2

      [first, second] = response["items"]
      assert first["title"] == "High urgency item"
      assert first["urgency_score"] == 85.0
      assert second["title"] == "Low urgency item"
      assert second["urgency_score"] == 25.0
    end
  end

  describe "POST /api/desk/:id/dismiss" do
    test "dismisses a desk item", %{conn: conn, org: org} do
      {:ok, item} =
        Intelligence.create_desk_item(%{
          organization_id: org.id,
          title: "Dismiss me",
          urgency_score: 50.0,
          item_type: "action_required",
          source_type: "project",
          source_id: "p1"
        })

      # Refresh DeskServer cache
      DeskServer.refresh(org.id)
      Process.sleep(50)

      conn = post(conn, ~p"/api/desk/#{item.id}/dismiss")
      response = json_response(conn, 200)

      assert response["status"] == "dismissed"
    end

    test "returns 404 for non-existent desk item", %{conn: conn} do
      fake_id = Ecto.UUID.generate()

      conn = post(conn, ~p"/api/desk/#{fake_id}/dismiss")

      assert json_response(conn, 404)["error"] == "Desk item not found"
    end
  end
end
