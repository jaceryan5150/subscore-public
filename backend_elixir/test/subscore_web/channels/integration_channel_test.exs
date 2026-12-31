defmodule SubscoreWeb.IntegrationChannelTest do
  use Subscore.DataCase, async: true

  alias Subscore.Integrations
  alias SubscoreWeb.IntegrationChannel

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Channel Test LLC"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "channel-test-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, connection} =
      Integrations.create_connection(%{
        organization_id: org.id,
        provider: "google",
        connected_by_user_id: user.id
      })

    socket = %Phoenix.Socket{
      assigns: %{
        user_id: user.id,
        organization_id: org.id
      }
    }

    %{org: org, user: user, connection: connection, socket: socket}
  end

  describe "join/3" do
    test "allows joining own org's connection", %{connection: conn, socket: socket} do
      assert {:ok, reply, _socket} =
               IntegrationChannel.join("integration:#{conn.id}", %{}, socket)

      assert reply.connection_id == conn.id
      assert reply.provider == "google"
    end

    test "rejects joining another org's connection", %{socket: socket} do
      {:ok, other_org} = Subscore.Accounts.create_organization(%{name: "Other Org"})

      {:ok, other_user} =
        Subscore.Accounts.create_user(%{
          email: "other-#{System.unique_integer()}@subscore.app",
          password: "password123",
          organization_id: other_org.id
        })

      {:ok, other_conn} =
        Integrations.create_connection(%{
          organization_id: other_org.id,
          provider: "google",
          connected_by_user_id: other_user.id
        })

      assert {:error, %{reason: "not_found"}} =
               IntegrationChannel.join("integration:#{other_conn.id}", %{}, socket)
    end

    test "rejects joining nonexistent connection", %{socket: socket} do
      assert {:error, %{reason: "not_found"}} =
               IntegrationChannel.join("integration:#{Ecto.UUID.generate()}", %{}, socket)
    end
  end

  describe "handle_info/2" do
    test "ignores events for other connections", %{connection: conn, socket: socket} do
      # Manually set the connection_id assign (normally set by join)
      socket = Phoenix.Socket.assign(socket, :connection_id, conn.id)

      event = %{
        type: "integration.sync_started",
        entity_id: Ecto.UUID.generate(),
        data: %{provider: "google"}
      }

      assert {:noreply, ^socket} = IntegrationChannel.handle_info(event, socket)
    end

    test "ignores unrelated events", %{connection: conn, socket: socket} do
      socket = Phoenix.Socket.assign(socket, :connection_id, conn.id)

      event = %{some_key: "value"}
      assert {:noreply, ^socket} = IntegrationChannel.handle_info(event, socket)
    end
  end
end
