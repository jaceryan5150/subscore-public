defmodule Subscore.ContractsTest do
  use Subscore.DataCase, async: true

  alias Subscore.Accounts
  alias Subscore.Contracts

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Test Sub LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "test-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  describe "contracts" do
    test "create_contract/1 creates a contract", %{org: org, user: user} do
      attrs = %{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        title: "ABC General - Office Building",
        gc_name: "ABC General Contractors",
        project_name: "Downtown Office Tower",
        source_file_url: "/uploads/contract.pdf",
        file_type: "application/pdf",
        file_size_bytes: 524_288
      }

      assert {:ok, contract} = Contracts.create_contract(attrs)
      assert contract.title == "ABC General - Office Building"
      assert contract.status == "not_started"
      assert contract.organization_id == org.id
    end

    test "list_contracts/1 returns contracts for org", %{org: org, user: user} do
      {:ok, _c} =
        Contracts.create_contract(%{
          organization_id: org.id,
          uploaded_by_user_id: user.id,
          title: "Test Contract",
          source_file_url: "/uploads/test.pdf",
          file_type: "application/pdf",
          file_size_bytes: 1024
        })

      contracts = Contracts.list_contracts(org.id)
      assert length(contracts) == 1
    end
  end
end
