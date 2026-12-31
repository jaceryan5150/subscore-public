defmodule SubscoreWeb.GenerationControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts

  setup do
    mock_response =
      Jason.encode!(%{
        "clauses" => %{
          "payment_terms_clause" => "Net 30 payment terms with 5% retainage.",
          "change_order_clause" => "Written change orders required.",
          "indemnity_clause" => "Mutual comparative indemnity.",
          "insurance_clause" => "CGL $1M per occurrence.",
          "warranty_clause" => "12-month warranty period.",
          "termination_clause" => "30-day written notice required.",
          "dispute_resolution_clause" => "Mediation then arbitration."
        },
        "notes" => ["Standard terms applied"],
        "risk_considerations" => []
      })

    Subscore.Kernel.LLM.Providers.Mock.set_response(
      {:ok, %{content: mock_response, usage: %{input_tokens: 100, output_tokens: 500}}}
    )

    {:ok, org} = Accounts.create_organization(%{name: "Gen Controller Test"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "gen-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  describe "POST /api/contracts/generate" do
    test "generates a draft contract", %{conn: conn} do
      params = %{
        "template_name" => "owner_direct",
        "description" => "HVAC work for new office, $300K, 90 days",
        "parameters" => %{
          "contractor_name" => "Test Mechanical",
          "owner_name" => "Test Properties",
          "project_name" => "Test Project",
          "scope_of_work" => "HVAC installation",
          "contract_amount" => "$300,000",
          "duration_days" => "90",
          "start_date" => "2026-05-01",
          "location" => "Austin, TX"
        }
      }

      conn = post(conn, ~p"/api/contracts/generate", params)
      response = json_response(conn, 201)

      assert response["contract"]["status"] == "draft"
      assert response["contract"]["title"] == "Test Project"
      assert is_binary(response["contract_text"])
      assert String.contains?(response["contract_text"], "Test Mechanical")
      assert is_list(response["notes"])
      assert is_list(response["risk_considerations"])
    end

    test "returns 400 for unknown template", %{conn: conn} do
      params = %{
        "template_name" => "nonexistent",
        "description" => "test",
        "parameters" => %{}
      }

      conn = post(conn, ~p"/api/contracts/generate", params)
      response = json_response(conn, 400)

      assert response["error"] =~ "template"
    end

    test "returns 400 for missing required fields", %{conn: conn} do
      conn = post(conn, ~p"/api/contracts/generate", %{})
      assert json_response(conn, 400)
    end
  end

  describe "GET /api/contracts/templates" do
    test "lists available templates", %{conn: conn} do
      conn = get(conn, ~p"/api/contracts/templates")
      response = json_response(conn, 200)

      assert is_list(response["templates"])
      assert length(response["templates"]) >= 3

      [template | _] = response["templates"]
      assert Map.has_key?(template, "name")
      assert Map.has_key?(template, "display_name")
      assert Map.has_key?(template, "required_fields")
    end
  end
end
