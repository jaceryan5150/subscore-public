defmodule Subscore.Integration.WorkspaceTest do
  @moduledoc "Integration test: workspace endpoint returns composed state"
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.{Intelligence, Projects}

  test "workspace composes desk + cabinet + conversation" do
    # 1. Create org and user (Supabase handles signup in production)
    {:ok, org} =
      Subscore.Accounts.create_organization(%{name: "Integration WS LLC"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "ws-int-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id,
        role: "admin"
      })

    {:ok, token, _claims} = Subscore.AuthHelper.encode_and_sign(user)
    org_id = org.id
    user_id = user.id

    auth_conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    # 2. Create a project
    {:ok, project} =
      Projects.create_project(%{
        name: "Riverside Plaza",
        organization_id: org_id,
        created_by_user_id: user_id,
        status: "active"
      })

    # 3. Create desk items
    Intelligence.create_desk_item(%{
      organization_id: org_id,
      title: "High risk clause in Riverside",
      urgency_score: 85.0,
      item_type: "risk_alert",
      source_type: "clause",
      source_id: "cl-123",
      project_id: project.id
    })

    # 4. Create a proactive insight
    Intelligence.create_insight(%{
      organization_id: org_id,
      insight_type: "pattern_detected",
      title: "Henderson uses broad indemnity",
      description: "Henderson GC uses broad indemnity in 80% of contracts",
      confidence: 0.92
    })

    # 5. Get workspace
    resp =
      auth_conn
      |> get(~p"/api/workspace")
      |> json_response(200)

    # Verify desk
    assert length(resp["desk"]["items"]) == 1
    assert hd(resp["desk"]["items"])["title"] == "High risk clause in Riverside"

    # Verify cabinet
    assert length(resp["cabinet"]["projects"]) == 1
    assert hd(resp["cabinet"]["projects"])["name"] == "Riverside Plaza"

    # Verify conversation
    assert resp["conversation"]["latestInsight"]["title"] == "Henderson uses broad indemnity"
  end
end
