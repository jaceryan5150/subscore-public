defmodule SubscoreWeb.WorkspaceControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.{Accounts, Intelligence, Projects}

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Workspace Test"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "ws-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  describe "GET /api/workspace" do
    test "returns empty workspace for new org", %{conn: conn} do
      conn = get(conn, ~p"/api/workspace")
      response = json_response(conn, 200)

      assert response["desk"] == %{"items" => [], "total" => 0, "overflow" => 0}
      assert response["cabinet"] == %{"projects" => []}
      assert response["conversation"] == %{"latestInsight" => nil}
    end

    test "returns desk items sorted by urgency", %{conn: conn, org: org} do
      Intelligence.create_desk_item(%{
        organization_id: org.id,
        title: "Low priority",
        urgency_score: 30.0,
        item_type: "deadline_approaching",
        source_type: "contract",
        source_id: "c1"
      })

      Intelligence.create_desk_item(%{
        organization_id: org.id,
        title: "High priority",
        urgency_score: 90.0,
        item_type: "risk_alert",
        source_type: "clause",
        source_id: "cl1"
      })

      conn = get(conn, ~p"/api/workspace")
      response = json_response(conn, 200)

      desk = response["desk"]
      assert length(desk["items"]) == 2
      assert hd(desk["items"])["title"] == "High priority"
    end

    test "returns overflow count when more than 5 desk items", %{conn: conn, org: org} do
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

      conn = get(conn, ~p"/api/workspace")
      response = json_response(conn, 200)

      desk = response["desk"]
      assert length(desk["items"]) == 5
      assert desk["total"] == 8
      assert desk["overflow"] == 3
    end

    test "returns projects in cabinet", %{conn: conn, org: org, user: user} do
      {:ok, _project} =
        Projects.create_project(%{
          name: "Riverside Plaza",
          organization_id: org.id,
          created_by_user_id: user.id,
          status: "active"
        })

      conn = get(conn, ~p"/api/workspace")
      response = json_response(conn, 200)

      projects = response["cabinet"]["projects"]
      assert length(projects) == 1
      assert hd(projects)["name"] == "Riverside Plaza"
    end

    test "returns latest insight for conversation bar", %{conn: conn, org: org} do
      Intelligence.create_insight(%{
        organization_id: org.id,
        insight_type: "pattern_detected",
        title: "Henderson GC pattern",
        description: "Henderson GC uses broad indemnity in 80% of contracts",
        confidence: 0.92
      })

      conn = get(conn, ~p"/api/workspace")
      response = json_response(conn, 200)

      insight = response["conversation"]["latestInsight"]
      assert insight["title"] == "Henderson GC pattern"
    end

    test "multi-tenant isolation", %{conn: conn} do
      {:ok, other_org} = Accounts.create_organization(%{name: "Other Org"})

      Intelligence.create_desk_item(%{
        organization_id: other_org.id,
        title: "Other org item",
        urgency_score: 90.0,
        item_type: "risk_alert",
        source_type: "contract",
        source_id: "c1"
      })

      conn = get(conn, ~p"/api/workspace")
      response = json_response(conn, 200)

      assert response["desk"]["items"] == []
    end
  end
end
