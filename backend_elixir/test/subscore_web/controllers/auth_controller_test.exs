defmodule SubscoreWeb.AuthControllerTest do
  use SubscoreWeb.ConnCase, async: true

  describe "POST /api/auth/signup" do
    test "creates account and returns token", %{conn: conn} do
      params = %{
        email: "signup-test-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organizationName: "Test Sub LLC"
      }

      conn = post(conn, ~p"/api/auth/signup", params)
      response = json_response(conn, 201)

      assert response["accessToken"]
      assert response["user"]["email"] == params.email
      assert response["organization"]["name"] == "Test Sub LLC"
    end
  end

  describe "POST /api/auth/login" do
    setup do
      {:ok, org} = Subscore.Accounts.create_organization(%{name: "Login Test"})

      {:ok, user} =
        Subscore.Accounts.create_user(%{
          email: "login-#{System.unique_integer()}@subscore.app",
          password: "password123",
          organization_id: org.id
        })

      %{user: user}
    end

    test "returns token for valid credentials", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/api/auth/login", %{
          email: user.email,
          password: "password123"
        })

      response = json_response(conn, 200)
      assert response["accessToken"]
      assert response["organization"]["name"] == "Login Test"
    end

    test "returns 401 for invalid credentials", %{conn: conn, user: user} do
      conn =
        post(conn, ~p"/api/auth/login", %{
          email: user.email,
          password: "wrongpassword"
        })

      assert json_response(conn, 401)
    end
  end
end
