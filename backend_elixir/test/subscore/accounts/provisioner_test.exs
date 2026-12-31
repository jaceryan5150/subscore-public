defmodule Subscore.Accounts.ProvisionerTest do
  use Subscore.DataCase, async: true

  alias Subscore.Accounts.Provisioner
  alias Subscore.Accounts

  test "returns existing user when supabase_user_id matches" do
    org = insert_org()
    user = insert_user(org, %{supabase_user_id: "existing-uuid"})

    {:ok, found_user} =
      Provisioner.find_or_create("existing-uuid", %{
        "email" => user.email
      })

    assert found_user.id == user.id
  end

  test "links existing user by email and sets supabase_user_id" do
    org = insert_org()
    user = insert_user(org, %{email: "known@example.com"})

    {:ok, linked_user} =
      Provisioner.find_or_create("new-supabase-uuid", %{
        "email" => "known@example.com"
      })

    assert linked_user.id == user.id
    assert linked_user.supabase_user_id == "new-supabase-uuid"
  end

  test "creates new org and user for unknown email" do
    {:ok, new_user} =
      Provisioner.find_or_create("brand-new-uuid", %{
        "email" => "brand-new@example.com"
      })

    assert new_user.supabase_user_id == "brand-new-uuid"
    assert new_user.email == "brand-new@example.com"
    assert new_user.organization_id != nil
  end

  test "derives org name from email domain" do
    {:ok, new_user} =
      Provisioner.find_or_create("domain-uuid", %{
        "email" => "user@acme-plumbing.com"
      })

    org = Accounts.get_organization!(new_user.organization_id)
    assert org.name == "Acme-plumbing"
  end

  test "returns error when no email in claims" do
    assert {:error, :no_email_in_claims} = Provisioner.find_or_create("some-uuid", %{})
  end

  # --- Helpers ---

  defp insert_org do
    {:ok, org} =
      Accounts.create_organization(%{
        name: "Test Org #{System.unique_integer([:positive])}"
      })

    org
  end

  defp insert_user(org, extra \\ %{}) do
    uniq = System.unique_integer([:positive])

    attrs =
      Map.merge(
        %{
          email: "test-#{uniq}@example.com",
          password: "password123456",
          first_name: "Test",
          last_name: "User",
          organization_id: org.id
        },
        extra
      )

    {:ok, user} = Accounts.create_user(attrs)
    user
  end
end
