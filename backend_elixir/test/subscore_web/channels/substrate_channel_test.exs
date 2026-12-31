defmodule SubscoreWeb.SubstrateChannelTest do
  use SubscoreWeb.ChannelCase, async: false

  alias Subscore.Accounts
  alias SubscoreWeb.UserSocket
  alias SubscoreWeb.SubstrateChannel

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Substrate Channel Test"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "substrate-channel-#{System.unique_integer([:positive])}@subscore.app",
        password: "testpassword123",
        organization_id: org.id
      })

    {:ok, token, _claims} = Subscore.AuthHelper.encode_and_sign(user)

    {:ok, socket} = connect(UserSocket, %{"token" => token})

    %{socket: socket, org: org, user: user}
  end

  describe "join/3" do
    test "joins substrate:pipeline:{id} channel", %{socket: socket} do
      correlation_id = Ecto.UUID.generate()

      assert {:ok, reply, _socket} =
               subscribe_and_join(
                 socket,
                 SubstrateChannel,
                 "substrate:pipeline:#{correlation_id}"
               )

      assert reply.correlation_id == correlation_id
    end
  end

  describe "handle_info/2" do
    test "pushes events matching correlation_id", %{socket: socket} do
      correlation_id = Ecto.UUID.generate()

      {:ok, _reply, socket} =
        subscribe_and_join(socket, SubstrateChannel, "substrate:pipeline:#{correlation_id}")

      # Simulate PubSub broadcast
      send(socket.channel_pid, %{
        type: "phase:started",
        correlation_id: correlation_id,
        data: %{phase: "extract", message: "Extracting..."}
      })

      assert_push "phase:started", %{phase: "extract", message: "Extracting..."}
    end

    test "filters events with different correlation_id", %{socket: socket} do
      correlation_id = Ecto.UUID.generate()
      other_id = Ecto.UUID.generate()

      {:ok, _reply, socket} =
        subscribe_and_join(socket, SubstrateChannel, "substrate:pipeline:#{correlation_id}")

      send(socket.channel_pid, %{
        type: "phase:started",
        correlation_id: other_id,
        data: %{phase: "extract"}
      })

      refute_push "phase:started", _
    end
  end
end
