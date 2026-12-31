defmodule Subscore.Contracts.ContractProjectTest do
  use Subscore.DataCase, async: true

  alias Subscore.Contracts
  alias Subscore.Projects

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Project FK Test"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "proj-fk-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    {:ok, project} =
      Projects.create_project(%{
        name: "Test Project",
        organization_id: org.id,
        created_by_user_id: user.id,
        status: "active"
      })

    %{org: org, user: user, project: project}
  end

  test "contract can belong_to a project", %{org: org, user: user, project: project} do
    {:ok, contract} =
      Contracts.create_contract(%{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        project_id: project.id,
        title: "Test Contract",
        source_file_url: "/uploads/test.pdf",
        file_type: "application/pdf",
        file_size_bytes: 1024
      })

    assert contract.project_id == project.id
  end

  test "contract project_id is optional", %{org: org, user: user} do
    {:ok, contract} =
      Contracts.create_contract(%{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        title: "Unlinked Contract",
        source_file_url: "/uploads/test2.pdf",
        file_type: "application/pdf",
        file_size_bytes: 1024
      })

    assert contract.project_id == nil
  end
end
