defmodule SubscoreWeb.WorkspaceChannelTest do
  use SubscoreWeb.ChannelCase, async: true

  alias Subscore.Accounts
  alias Subscore.Kernel.EventBus
  alias SubscoreWeb.UserSocket

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "WS Channel Test"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "ws-chan-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)
    {:ok, socket} = connect(UserSocket, %{"token" => token})

    %{socket: socket, org: org, user: user}
  end

  test "joins workspace channel for own org", %{socket: socket, org: org} do
    {:ok, reply, _socket} = subscribe_and_join(socket, "workspace:#{org.id}", %{})
    assert reply == %{}
  end

  test "rejects join for different org", %{socket: socket} do
    {:ok, other_org} = Accounts.create_organization(%{name: "Other Org"})

    assert {:error, %{reason: "unauthorized"}} =
             subscribe_and_join(socket, "workspace:#{other_org.id}", %{})
  end

  test "receives workspace events", %{socket: socket, org: org} do
    {:ok, _reply, _socket} = subscribe_and_join(socket, "workspace:#{org.id}", %{})

    # Simulate an event broadcast to the org workspace topic
    EventBus.broadcast(
      EventBus.org_topic(org.id, "workspace"),
      %{type: "desk_updated", data: %{item_count: 3}}
    )

    assert_push "desk_updated", %{data: %{item_count: 3}}
  end
end
