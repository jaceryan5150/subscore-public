defmodule SubscoreWeb.ContractControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Contract Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "contract-test-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  describe "GET /api/contracts" do
    test "returns empty list when no contracts", %{conn: conn} do
      conn = get(conn, ~p"/api/contracts")
      assert json_response(conn, 200) == %{"contracts" => [], "total" => 0}
    end
  end

  describe "GET /api/contracts/:id" do
    test "returns contract by id", %{conn: conn, org: org, user: user} do
      {:ok, contract} =
        Subscore.Contracts.create_contract(%{
          organization_id: org.id,
          uploaded_by_user_id: user.id,
          title: "Test Contract",
          source_file_url: "/uploads/test.pdf",
          file_type: "application/pdf",
          file_size_bytes: 1024
        })

      conn = get(conn, ~p"/api/contracts/#{contract.id}")
      response = json_response(conn, 200)
      assert response["contract"]["id"] == contract.id
      assert response["contract"]["title"] == "Test Contract"
    end

    test "returns 404 for missing contract", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = get(conn, ~p"/api/contracts/#{fake_id}")
      assert json_response(conn, 404)
    end
  end
end
