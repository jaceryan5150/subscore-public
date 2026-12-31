defmodule SubscoreWeb.ProjectControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts
  alias Subscore.Projects

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Projects Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "proj-test-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  defp create_project(org) do
    {:ok, project} =
      Projects.create_project(%{
        "name" => "Test Project",
        "description" => "A test project",
        "status" => "active",
        "address" => "123 Main St",
        "city" => "Austin",
        "state" => "TX",
        "organization_id" => org.id
      })

    project
  end

  defp create_other_org_project do
    {:ok, other_org} = Accounts.create_organization(%{name: "Other Org LLC"})

    {:ok, project} =
      Projects.create_project(%{
        "name" => "Other Org Project",
        "organization_id" => other_org.id
      })

    {other_org, project}
  end

  # --- index ---

  describe "GET /api/projects" do
    test "returns empty list when no projects", %{conn: conn} do
      conn = get(conn, ~p"/api/projects")
      response = json_response(conn, 200)
      assert response["projects"] == []
      assert response["total"] == 0
    end

    test "returns projects for the org", %{conn: conn, org: org} do
      project = create_project(org)

      conn = get(conn, ~p"/api/projects")
      response = json_response(conn, 200)

      assert response["total"] == 1
      assert [returned] = response["projects"]
      assert returned["id"] == project.id
      assert returned["name"] == "Test Project"
      assert returned["status"] == "active"
    end

    test "does NOT return projects from another org", %{conn: conn, org: org} do
      _own_project = create_project(org)
      {_other_org, _other_project} = create_other_org_project()

      conn = get(conn, ~p"/api/projects")
      response = json_response(conn, 200)

      assert response["total"] == 1
      assert length(response["projects"]) == 1
    end
  end

  # --- show ---

  describe "GET /api/projects/:id" do
    test "returns project by id with members list", %{conn: conn, org: org, user: user} do
      project = create_project(org)
      {:ok, _member} = Projects.add_member(project.id, user.id, "superintendent")

      conn = get(conn, ~p"/api/projects/#{project.id}")
      response = json_response(conn, 200)

      assert response["project"]["id"] == project.id
      assert response["project"]["name"] == "Test Project"
      assert is_list(response["project"]["members"])
      assert length(response["project"]["members"]) == 1

      [member] = response["project"]["members"]
      assert member["role"] == "superintendent"
      assert member["userId"] == user.id
    end

    test "returns 404 for non-existent id", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = get(conn, ~p"/api/projects/#{fake_id}")
      assert json_response(conn, 404)["error"] == "Project not found"
    end

    test "returns 404 for project belonging to different org", %{conn: conn} do
      {_other_org, other_project} = create_other_org_project()

      conn = get(conn, ~p"/api/projects/#{other_project.id}")
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- create ---

  describe "POST /api/projects" do
    test "creates project with valid params, returns 201", %{conn: conn, org: org} do
      params = %{
        "project" => %{
          "name" => "New Build",
          "description" => "A new construction project",
          "status" => "active",
          "address" => "456 Oak Ave",
          "city" => "Dallas",
          "state" => "TX"
        }
      }

      conn = post(conn, ~p"/api/projects", params)
      response = json_response(conn, 201)

      assert response["project"]["name"] == "New Build"
      assert response["project"]["status"] == "active"
      assert response["project"]["organizationId"] == org.id
    end

    test "returns 422 with error map for invalid params (missing name)", %{conn: conn} do
      params = %{
        "project" => %{
          "description" => "Missing the name field"
        }
      }

      conn = post(conn, ~p"/api/projects", params)
      response = json_response(conn, 422)

      assert is_map(response["error"])
      assert response["error"]["name"] != nil
    end
  end

  # --- update ---

  describe "PUT /api/projects/:id" do
    test "updates project, returns 200", %{conn: conn, org: org} do
      project = create_project(org)

      params = %{
        "project" => %{
          "name" => "Updated Name",
          "status" => "complete"
        }
      }

      conn = put(conn, ~p"/api/projects/#{project.id}", params)
      response = json_response(conn, 200)

      assert response["project"]["name"] == "Updated Name"
      assert response["project"]["status"] == "complete"
    end

    test "returns 404 for non-existent project", %{conn: conn} do
      fake_id = Ecto.UUID.generate()

      params = %{"project" => %{"name" => "Nope"}}

      conn = put(conn, ~p"/api/projects/#{fake_id}", params)
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- delete ---

  describe "DELETE /api/projects/:id" do
    test "deletes project, returns 204", %{conn: conn, org: org} do
      project = create_project(org)

      conn = delete(conn, ~p"/api/projects/#{project.id}")
      assert response(conn, 204)

      # Verify it's gone
      assert Projects.get_project(project.id) == nil
    end

    test "returns 404 for non-existent project", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = delete(conn, ~p"/api/projects/#{fake_id}")
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- add_member ---

  describe "POST /api/projects/:project_id/members" do
    test "adds member to project, returns 201", %{conn: conn, org: org, user: user} do
      project = create_project(org)

      params = %{"user_id" => user.id, "role" => "foreman"}

      conn = post(conn, ~p"/api/projects/#{project.id}/members", params)
      response = json_response(conn, 201)

      assert response["member"]["userId"] == user.id
      assert response["member"]["role"] == "foreman"
      assert response["member"]["projectId"] == project.id
    end

    test "returns 404 if project not found", %{conn: conn, user: user} do
      fake_id = Ecto.UUID.generate()

      params = %{"user_id" => user.id, "role" => "member"}

      conn = post(conn, ~p"/api/projects/#{fake_id}/members", params)
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- daily_logs ---

  describe "GET /api/projects/:project_id/daily_logs" do
    test "lists daily logs for project", %{conn: conn, org: org, user: user} do
      project = create_project(org)

      {:ok, _log} =
        Projects.create_daily_log(%{
          "log_date" => Date.to_string(Date.utc_today()),
          "weather_condition" => "clear",
          "crew_count" => 5,
          "work_performed" => "Installed conduit",
          "project_id" => project.id,
          "created_by_user_id" => user.id
        })

      conn = get(conn, ~p"/api/projects/#{project.id}/daily_logs")
      response = json_response(conn, 200)

      assert length(response["daily_logs"]) == 1
      assert hd(response["daily_logs"])["workPerformed"] == "Installed conduit"
    end

    test "returns 404 if project not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = get(conn, ~p"/api/projects/#{fake_id}/daily_logs")
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- create_daily_log ---

  describe "POST /api/projects/:project_id/daily_logs" do
    test "creates daily log, returns 201", %{conn: conn, org: org} do
      project = create_project(org)

      params = %{
        "daily_log" => %{
          "log_date" => Date.to_string(Date.utc_today()),
          "weather_condition" => "clear",
          "crew_count" => 5,
          "work_performed" => "Installed conduit in building A"
        }
      }

      conn = post(conn, ~p"/api/projects/#{project.id}/daily_logs", params)
      response = json_response(conn, 201)

      assert response["daily_log"]["workPerformed"] == "Installed conduit in building A"
      assert response["daily_log"]["crewCount"] == 5
      assert response["daily_log"]["projectId"] == project.id
    end

    test "returns 422 for invalid params", %{conn: conn, org: org} do
      project = create_project(org)

      params = %{
        "daily_log" => %{
          "work_performed" => "Missing required log_date"
        }
      }

      conn = post(conn, ~p"/api/projects/#{project.id}/daily_logs", params)
      response = json_response(conn, 422)

      assert is_map(response["error"])
    end

    test "returns 404 if project not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()

      params = %{
        "daily_log" => %{
          "log_date" => Date.to_string(Date.utc_today()),
          "weather_condition" => "clear",
          "crew_count" => 5,
          "work_performed" => "Work"
        }
      }

      conn = post(conn, ~p"/api/projects/#{fake_id}/daily_logs", params)
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- change_orders ---

  describe "GET /api/projects/:project_id/change_orders" do
    test "lists change orders for project", %{conn: conn, org: org, user: user} do
      project = create_project(org)

      {:ok, _co} =
        Projects.create_change_order(%{
          "title" => "Extra outlet",
          "description" => "Client requested additional outlet",
          "amount" => "1500.00",
          "reason" => "client_request",
          "project_id" => project.id,
          "created_by_user_id" => user.id
        })

      conn = get(conn, ~p"/api/projects/#{project.id}/change_orders")
      response = json_response(conn, 200)

      assert length(response["change_orders"]) == 1
      assert hd(response["change_orders"])["title"] == "Extra outlet"
    end

    test "returns 404 if project not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = get(conn, ~p"/api/projects/#{fake_id}/change_orders")
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- create_change_order ---

  describe "POST /api/projects/:project_id/change_orders" do
    test "creates change order, returns 201", %{conn: conn, org: org} do
      project = create_project(org)

      params = %{
        "change_order" => %{
          "title" => "Additional outlet in Room 201",
          "description" => "Client requested additional outlet",
          "amount" => "1500.00",
          "reason" => "client_request"
        }
      }

      conn = post(conn, ~p"/api/projects/#{project.id}/change_orders", params)
      response = json_response(conn, 201)

      assert response["change_order"]["title"] == "Additional outlet in Room 201"
      assert response["change_order"]["projectId"] == project.id
    end

    test "verifies auto-numbering (co_number is assigned)", %{conn: conn, org: org} do
      project = create_project(org)

      params = %{
        "change_order" => %{
          "title" => "First CO",
          "description" => "First change order",
          "amount" => "500.00"
        }
      }

      conn1 = post(conn, ~p"/api/projects/#{project.id}/change_orders", params)
      response1 = json_response(conn1, 201)
      assert response1["change_order"]["coNumber"] == "001"

      params2 = %{
        "change_order" => %{
          "title" => "Second CO",
          "description" => "Second change order",
          "amount" => "300.00"
        }
      }

      conn2 = post(conn, ~p"/api/projects/#{project.id}/change_orders", params2)
      response2 = json_response(conn2, 201)
      assert response2["change_order"]["coNumber"] == "002"
    end

    test "returns 404 if project not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()

      params = %{
        "change_order" => %{
          "title" => "CO on missing project",
          "amount" => "100.00"
        }
      }

      conn = post(conn, ~p"/api/projects/#{fake_id}/change_orders", params)
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- rfis ---

  describe "GET /api/projects/:project_id/rfis" do
    test "lists RFIs for project", %{conn: conn, org: org, user: user} do
      project = create_project(org)

      {:ok, _rfi} =
        Projects.create_rfi(%{
          "subject" => "Conduit routing",
          "question" => "What is the preferred routing?",
          "project_id" => project.id,
          "created_by_user_id" => user.id
        })

      conn = get(conn, ~p"/api/projects/#{project.id}/rfis")
      response = json_response(conn, 200)

      assert length(response["rfis"]) == 1
      assert hd(response["rfis"])["subject"] == "Conduit routing"
    end

    test "returns 404 if project not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = get(conn, ~p"/api/projects/#{fake_id}/rfis")
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end

  # --- create_rfi ---

  describe "POST /api/projects/:project_id/rfis" do
    test "creates RFI, returns 201", %{conn: conn, org: org} do
      project = create_project(org)

      params = %{
        "rfi" => %{
          "subject" => "Conduit routing clarification",
          "question" => "What is the preferred routing for conduit in corridor B?"
        }
      }

      conn = post(conn, ~p"/api/projects/#{project.id}/rfis", params)
      response = json_response(conn, 201)

      assert response["rfi"]["subject"] == "Conduit routing clarification"
      assert response["rfi"]["projectId"] == project.id
    end

    test "verifies auto-numbering (rfi_number is assigned)", %{conn: conn, org: org} do
      project = create_project(org)

      params1 = %{
        "rfi" => %{
          "subject" => "First RFI",
          "question" => "Question one?"
        }
      }

      conn1 = post(conn, ~p"/api/projects/#{project.id}/rfis", params1)
      response1 = json_response(conn1, 201)
      assert response1["rfi"]["rfiNumber"] == "001"

      params2 = %{
        "rfi" => %{
          "subject" => "Second RFI",
          "question" => "Question two?"
        }
      }

      conn2 = post(conn, ~p"/api/projects/#{project.id}/rfis", params2)
      response2 = json_response(conn2, 201)
      assert response2["rfi"]["rfiNumber"] == "002"
    end

    test "returns 404 if project not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()

      params = %{
        "rfi" => %{
          "subject" => "RFI on missing project",
          "question" => "Does this project exist?"
        }
      }

      conn = post(conn, ~p"/api/projects/#{fake_id}/rfis", params)
      assert json_response(conn, 404)["error"] == "Project not found"
    end
  end
end
