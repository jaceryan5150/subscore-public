defmodule SubscoreWeb.EstimateControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts
  alias Subscore.Estimating

  @valid_estimate_attrs %{
    "name" => "Test Estimate",
    "description" => "A test estimate",
    "job_name" => "Test Job",
    "status" => "draft"
  }

  @valid_line_item_attrs %{
    "description" => "Copper Wire 12 AWG",
    "quantity" => "100",
    "uom" => "LF",
    "material_unit_cost" => "2.50"
  }

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Estimating Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "est-test-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  defp create_estimate(org, user, attrs \\ %{}) do
    merged =
      Map.merge(
        %{
          "name" => "Default Estimate",
          "organization_id" => org.id,
          "created_by_user_id" => user.id,
          "status" => "draft"
        },
        attrs
      )

    {:ok, estimate} = Estimating.create_estimate(merged)
    estimate
  end

  defp setup_other_org(_context) do
    {:ok, org2} = Accounts.create_organization(%{name: "Other Org LLC"})

    {:ok, user2} =
      Accounts.create_user(%{
        email: "other-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org2.id
      })

    {:ok, token2, _} = Subscore.AuthHelper.encode_and_sign(user2)

    conn2 =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token2}")

    %{org2: org2, user2: user2, conn2: conn2}
  end

  # ── INDEX ──────────────────────────────────────────────────────────────

  describe "GET /api/estimates" do
    test "returns empty list when no estimates", %{conn: conn} do
      conn = get(conn, ~p"/api/estimates")
      response = json_response(conn, 200)
      assert response["estimates"] == []
      assert response["total"] == 0
    end

    test "returns estimates for the org", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user, %{"name" => "Electrical Rough-In"})
      conn = get(conn, ~p"/api/estimates")
      response = json_response(conn, 200)

      assert length(response["estimates"]) == 1
      assert hd(response["estimates"])["id"] == estimate.id
      assert hd(response["estimates"])["name"] == "Electrical Rough-In"
      assert response["total"] == 1
    end

    test "does not return estimates from another org", %{conn: conn, org: org, user: user} do
      %{org2: org2, user2: user2, conn2: conn2} = setup_other_org(%{})

      _our_estimate = create_estimate(org, user, %{"name" => "Our Estimate"})
      _their_estimate = create_estimate(org2, user2, %{"name" => "Their Estimate"})

      # Our request sees only our estimate
      resp1 = conn |> get(~p"/api/estimates") |> json_response(200)
      assert length(resp1["estimates"]) == 1
      assert hd(resp1["estimates"])["name"] == "Our Estimate"

      # Their request sees only their estimate
      resp2 = conn2 |> get(~p"/api/estimates") |> json_response(200)
      assert length(resp2["estimates"]) == 1
      assert hd(resp2["estimates"])["name"] == "Their Estimate"
    end
  end

  # ── SHOW ───────────────────────────────────────────────────────────────

  describe "GET /api/estimates/:id" do
    test "returns estimate by id with detail fields", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user, %{"name" => "Detail Test", "notes" => "Some notes"})
      conn = get(conn, ~p"/api/estimates/#{estimate.id}")
      response = json_response(conn, 200)

      assert response["estimate"]["id"] == estimate.id
      assert response["estimate"]["name"] == "Detail Test"
      assert response["estimate"]["notes"] == "Some notes"
      # Detail fields should be present
      assert Map.has_key?(response["estimate"], "sections")
      assert Map.has_key?(response["estimate"], "lineItems")
      assert Map.has_key?(response["estimate"], "bid")
    end

    test "returns 404 for non-existent id", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = get(conn, ~p"/api/estimates/#{fake_id}")
      assert json_response(conn, 404)["error"] == "Estimate not found"
    end

    test "returns 404 for estimate belonging to different org", %{
      conn: conn,
      org: _org,
      user: _user
    } do
      %{org2: org2, user2: user2} = setup_other_org(%{})
      their_estimate = create_estimate(org2, user2, %{"name" => "Their Secret Estimate"})

      conn = get(conn, ~p"/api/estimates/#{their_estimate.id}")
      assert json_response(conn, 404)["error"] == "Estimate not found"
    end
  end

  # ── CREATE ─────────────────────────────────────────────────────────────

  describe "POST /api/estimates" do
    test "creates estimate with valid params, returns 201", %{conn: conn, org: org, user: user} do
      conn = post(conn, ~p"/api/estimates", %{"estimate" => @valid_estimate_attrs})
      response = json_response(conn, 201)

      assert response["estimate"]["name"] == "Test Estimate"
      assert response["estimate"]["description"] == "A test estimate"
      assert response["estimate"]["jobName"] == "Test Job"
      assert response["estimate"]["status"] == "draft"
      assert response["estimate"]["organizationId"] == org.id

      # Verify it was actually persisted
      created = Estimating.get_estimate(response["estimate"]["id"])
      assert created != nil
      assert created.created_by_user_id == user.id
    end

    test "returns 422 with error map for invalid params (missing name)", %{conn: conn} do
      conn = post(conn, ~p"/api/estimates", %{"estimate" => %{"description" => "No name"}})
      response = json_response(conn, 422)

      assert is_map(response["error"])
      assert response["error"]["name"] != nil
    end
  end

  # ── UPDATE ─────────────────────────────────────────────────────────────

  describe "PATCH /api/estimates/:id" do
    test "updates estimate, returns 200", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user, %{"name" => "Original Name"})

      conn =
        patch(conn, ~p"/api/estimates/#{estimate.id}", %{
          "estimate" => %{"name" => "Updated Name", "status" => "in_progress"}
        })

      response = json_response(conn, 200)
      assert response["estimate"]["name"] == "Updated Name"
      assert response["estimate"]["status"] == "in_progress"
    end

    test "returns 404 for non-existent estimate", %{conn: conn} do
      fake_id = Ecto.UUID.generate()

      conn =
        patch(conn, ~p"/api/estimates/#{fake_id}", %{
          "estimate" => %{"name" => "Nope"}
        })

      assert json_response(conn, 404)["error"] == "Estimate not found"
    end

    test "returns 422 for invalid update params", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user)

      conn =
        patch(conn, ~p"/api/estimates/#{estimate.id}", %{
          "estimate" => %{"status" => "bogus_status"}
        })

      response = json_response(conn, 422)
      assert is_map(response["error"])
      assert response["error"]["status"] != nil
    end
  end

  # ── DELETE ─────────────────────────────────────────────────────────────

  describe "DELETE /api/estimates/:id" do
    test "deletes estimate, returns 204", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user)

      conn = delete(conn, ~p"/api/estimates/#{estimate.id}")
      assert response(conn, 204)

      # Verify actually deleted
      assert Estimating.get_estimate(estimate.id) == nil
    end

    test "returns 404 for non-existent estimate", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = delete(conn, ~p"/api/estimates/#{fake_id}")
      assert json_response(conn, 404)["error"] == "Estimate not found"
    end
  end

  # ── ADD LINE ITEM ──────────────────────────────────────────────────────

  describe "POST /api/estimates/:estimate_id/line_items" do
    test "adds line item to estimate, returns 201", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user)

      conn =
        post(conn, ~p"/api/estimates/#{estimate.id}/line_items", %{
          "line_item" => @valid_line_item_attrs
        })

      response = json_response(conn, 201)
      assert response["line_item"]["description"] == "Copper Wire 12 AWG"
      assert response["line_item"]["uom"] == "LF"
      assert response["line_item"]["estimateId"] == estimate.id
    end

    test "returns 404 if estimate not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()

      conn =
        post(conn, ~p"/api/estimates/#{fake_id}/line_items", %{
          "line_item" => @valid_line_item_attrs
        })

      assert json_response(conn, 404)["error"] == "Estimate not found"
    end

    test "returns 422 for invalid line item params", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user)

      conn =
        post(conn, ~p"/api/estimates/#{estimate.id}/line_items", %{
          "line_item" => %{"uom" => "EA"}
        })

      response = json_response(conn, 422)
      assert is_map(response["error"])
      assert response["error"]["description"] != nil
    end
  end

  # ── RECALCULATE ────────────────────────────────────────────────────────

  describe "POST /api/estimates/:estimate_id/recalculate" do
    test "recalculates totals, returns 200", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user)

      conn = post(conn, ~p"/api/estimates/#{estimate.id}/recalculate")
      response = json_response(conn, 200)

      assert response["estimate"]["id"] == estimate.id
      # After recalculation the totals should be present (zeroes if no line items)
      assert Map.has_key?(response["estimate"], "subtotal")
      assert Map.has_key?(response["estimate"], "grandTotal")
    end

    test "returns 404 if estimate not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = post(conn, ~p"/api/estimates/#{fake_id}/recalculate")
      assert json_response(conn, 404)["error"] == "Estimate not found"
    end
  end

  # ── GENERATE BID ───────────────────────────────────────────────────────

  describe "POST /api/estimates/:estimate_id/bid" do
    test "creates bid from estimate grand total, returns 201", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user)
      # grand_total is nil until recalculated — must recalculate before generating a bid
      post(conn, ~p"/api/estimates/#{estimate.id}/recalculate")

      conn =
        post(conn, ~p"/api/estimates/#{estimate.id}/bid", %{
          "bid" => %{"notes" => "Ready to submit"}
        })

      response = json_response(conn, 201)
      assert response["bid"]["estimateId"] == estimate.id
      assert response["bid"]["status"] == "pending"
      assert is_number(response["bid"]["bidAmount"])
      assert response["bid"]["notes"] == "Ready to submit"
    end

    test "returns 404 if estimate not found", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = post(conn, ~p"/api/estimates/#{fake_id}/bid", %{"bid" => %{}})
      assert json_response(conn, 404)["error"] == "Estimate not found"
    end

    test "returns 422 if estimate already has a bid", %{conn: conn, org: org, user: user} do
      estimate = create_estimate(org, user)
      # Recalculate so grand_total is set, then create the first bid
      post(conn, ~p"/api/estimates/#{estimate.id}/recalculate")
      post(conn, ~p"/api/estimates/#{estimate.id}/bid", %{"bid" => %{}})
      # Try to create a second bid
      conn2 = post(conn, ~p"/api/estimates/#{estimate.id}/bid", %{"bid" => %{}})
      assert json_response(conn2, 422)["error"] =~ "already has a bid"
    end

    test "returns 404 for estimate owned by different org", %{conn: conn} do
      %{org2: other_org, user2: other_user} = setup_other_org(%{})
      other_estimate = create_estimate(other_org, other_user)

      conn = post(conn, ~p"/api/estimates/#{other_estimate.id}/bid", %{"bid" => %{}})
      assert json_response(conn, 404)["error"] == "Estimate not found"
    end
  end
end
