defmodule SubscoreWeb.AnalysisChannelTest do
  use SubscoreWeb.ChannelCase, async: false

  alias Subscore.Accounts
  alias Subscore.Contracts
  alias SubscoreWeb.UserSocket

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Channel Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "channel-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    {:ok, contract} =
      Contracts.create_contract(%{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        title: "Channel Test Contract",
        source_file_url: "dummy/file.pdf",
        file_type: "application/pdf",
        file_size_bytes: 1024
      })

    {:ok, analysis} =
      Contracts.create_analysis(%{
        contract_id: contract.id,
        status: "in_progress"
      })

    {:ok, socket} = connect(UserSocket, %{"token" => token})

    {:ok, socket: socket, org: org, user: user, analysis: analysis}
  end

  test "join analysis:id succeeds for org member", %{socket: socket, analysis: analysis} do
    {:ok, reply, _socket} = subscribe_and_join(socket, "analysis:#{analysis.id}", %{})

    assert reply.analysisId == analysis.id
    assert reply.status == "in_progress"
  end

  test "join analysis:id returns error for unknown analysis", %{socket: socket} do
    fake_id = Ecto.UUID.generate()

    assert {:error, %{reason: "analysis not found"}} =
             subscribe_and_join(socket, "analysis:#{fake_id}", %{})
  end

  test "join analysis:id returns error for another org's analysis", %{socket: socket} do
    # Create a different org's analysis
    {:ok, other_org} = Accounts.create_organization(%{name: "Other Org"})

    {:ok, other_user} =
      Accounts.create_user(%{
        email: "other-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: other_org.id
      })

    {:ok, other_contract} =
      Contracts.create_contract(%{
        organization_id: other_org.id,
        uploaded_by_user_id: other_user.id,
        title: "Other Contract",
        source_file_url: "dummy/other.pdf",
        file_type: "application/pdf",
        file_size_bytes: 1024
      })

    {:ok, other_analysis} =
      Contracts.create_analysis(%{contract_id: other_contract.id, status: "not_started"})

    assert {:error, %{reason: "unauthorized"}} =
             subscribe_and_join(socket, "analysis:#{other_analysis.id}", %{})
  end

  test "socket connect fails without token" do
    assert :error = connect(UserSocket, %{})
  end

  test "socket connect fails with invalid token" do
    assert :error = connect(UserSocket, %{"token" => "invalid.jwt.token"})
  end
end
