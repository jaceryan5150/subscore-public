defmodule Subscore.Integration.FullFlowTest do
  @moduledoc "End-to-end: create org + user -> create contract -> list -> view -> delete"
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts

  test "full contract lifecycle" do
    # 1. Create org and user directly (Supabase handles signup in production)
    {:ok, org} = Accounts.create_organization(%{name: "E2E Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "e2e-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id,
        role: "admin"
      })

    # 2. Get Supabase-style JWT
    {:ok, token, _claims} = Subscore.AuthHelper.encode_and_sign(user)
    auth_conn = build_conn() |> put_req_header("authorization", "Bearer #{token}")

    # 3. List contracts (empty)
    conn = get(auth_conn, ~p"/api/contracts")
    assert %{"contracts" => [], "total" => 0} = json_response(conn, 200)

    # 4. Create a contract directly via context
    {:ok, contract} =
      Subscore.Contracts.create_contract(%{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        title: "E2E Test Contract",
        source_file_url: "/uploads/test.pdf",
        file_type: "application/pdf",
        file_size_bytes: 2048
      })

    # 5. List contracts (one result)
    conn = get(auth_conn, ~p"/api/contracts")
    %{"contracts" => contracts} = json_response(conn, 200)
    assert length(contracts) == 1

    # 6. View contract
    conn = get(auth_conn, ~p"/api/contracts/#{contract.id}")
    %{"contract" => c} = json_response(conn, 200)
    assert c["title"] == "E2E Test Contract"

    # 7. Get /auth/me
    conn = get(auth_conn, ~p"/api/auth/me")
    %{"user" => me} = json_response(conn, 200)
    assert me["email"] =~ "e2e-"

    # 8. Delete contract
    conn = delete(auth_conn, ~p"/api/contracts/#{contract.id}")
    assert response(conn, 204)

    # 9. Verify deleted
    conn = get(auth_conn, ~p"/api/contracts")
    assert %{"contracts" => []} = json_response(conn, 200)
  end
end
