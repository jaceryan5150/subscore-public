defmodule Subscore.AccountsTest do
  use Subscore.DataCase, async: true

  alias Subscore.Accounts
  alias Subscore.Accounts.Organization

  describe "organizations" do
    test "create_organization/1 with valid data creates an organization" do
      attrs = %{name: "Test Electrical LLC", industry: "electrical"}

      assert {:ok, %Organization{} = org} = Accounts.create_organization(attrs)
      assert org.name == "Test Electrical LLC"
      assert org.industry == "electrical"
      assert org.id != nil
    end

    test "create_organization/1 with missing name returns error" do
      assert {:error, %Ecto.Changeset{}} = Accounts.create_organization(%{})
    end
  end
end
