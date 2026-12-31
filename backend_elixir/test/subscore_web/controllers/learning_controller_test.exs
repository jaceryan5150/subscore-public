defmodule SubscoreWeb.LearningControllerTest do
  # async: false because SignalCollector is a shared named GenServer
  use SubscoreWeb.ConnCase, async: false

  alias Subscore.Accounts
  alias Subscore.Intelligence.SignalCollector

  setup do
    # Allow the GenServer process to use our sandbox connection
    Ecto.Adapters.SQL.Sandbox.allow(
      Subscore.Repo,
      self(),
      Process.whereis(SignalCollector)
    )

    # Flush any stale signals (now that sandbox allows the write)
    SignalCollector.flush()

    {:ok, org} = Accounts.create_organization(%{name: "Learning Test"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "learning-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    %{conn: conn, org: org, user: user}
  end

  describe "POST /api/learning/events" do
    test "records a single behavioral event", %{conn: conn} do
      events = [
        %{
          "signal_type" => "card_clicked",
          "entity_type" => "desk_item",
          "entity_id" => "di_123",
          "value" => %{"source" => "workspace"}
        }
      ]

      conn = post(conn, ~p"/api/learning/events", %{"events" => events})
      response = json_response(conn, 200)

      assert response["recorded"] == 1
      assert response["rejected"] == 0
    end

    test "records multiple events", %{conn: conn} do
      events =
        for signal_type <-
              ~w(card_clicked card_dismissed insight_engaged detail_viewed time_spent) do
          %{
            "signal_type" => signal_type,
            "entity_type" => "contract",
            "entity_id" => "c_#{signal_type}"
          }
        end

      conn = post(conn, ~p"/api/learning/events", %{"events" => events})
      response = json_response(conn, 200)

      assert response["recorded"] == 5
      assert response["rejected"] == 0

      # Give the async casts time to process
      Process.sleep(50)
      assert SignalCollector.buffer_size() == 5
    end

    test "rejects invalid signal types", %{conn: conn} do
      events = [
        %{
          "signal_type" => "invalid_type",
          "entity_type" => "contract",
          "entity_id" => "c_1"
        }
      ]

      conn = post(conn, ~p"/api/learning/events", %{"events" => events})
      response = json_response(conn, 200)

      assert response["recorded"] == 0
      assert response["rejected"] == 1
    end

    test "returns 400 for missing events key", %{conn: conn} do
      conn = post(conn, ~p"/api/learning/events", %{"not_events" => []})
      response = json_response(conn, 400)

      assert response["error"] == "events array is required"
    end
  end
end
