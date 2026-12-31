defmodule SubscoreWeb.ConversationControllerTest do
  use SubscoreWeb.ConnCase, async: true

  alias Subscore.Accounts

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Conversation Test"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "conv-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  describe "POST /api/conversation/chat" do
    test "returns AI response for user message", %{conn: conn} do
      conn = post(conn, ~p"/api/conversation/chat", %{"message" => "What contracts do I have?"})
      response = json_response(conn, 200)

      assert is_binary(response["response"])
      assert response["response"] != ""
    end

    test "returns 400 for missing message", %{conn: conn} do
      conn = post(conn, ~p"/api/conversation/chat", %{})
      response = json_response(conn, 400)

      assert response["error"] == "message is required"
    end

    test "returns 400 for empty message", %{conn: conn} do
      conn = post(conn, ~p"/api/conversation/chat", %{"message" => ""})
      response = json_response(conn, 400)

      assert response["error"] == "message is required"
    end

    test "returns 401 without auth" do
      conn = build_conn()
      conn = post(conn, ~p"/api/conversation/chat", %{"message" => "hello"})

      assert json_response(conn, 401)
    end
  end
end
