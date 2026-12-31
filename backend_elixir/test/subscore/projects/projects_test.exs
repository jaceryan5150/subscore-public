defmodule Subscore.ProjectsTest do
  use Subscore.DataCase, async: true

  alias Subscore.Accounts
  alias Subscore.Projects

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

  # --- Helper ---

  defp create_project!(org) do
    {:ok, project} =
      Projects.create_project(%{
        "name" => "Downtown Office Tower",
        "organization_id" => org.id
      })

    project
  end

  # --- list_projects/2 ---

  describe "list_projects/2" do
    test "returns projects for the given org", %{org: org} do
      create_project!(org)

      projects = Projects.list_projects(org.id)
      assert length(projects) == 1
      assert hd(projects).name == "Downtown Office Tower"
    end

    test "returns empty list when no projects exist", %{org: org} do
      assert Projects.list_projects(org.id) == []
    end

    test "filters by status when provided", %{org: org} do
      create_project!(org)

      {:ok, _active} =
        Projects.create_project(%{
          "name" => "Active Project",
          "organization_id" => org.id,
          "status" => "active"
        })

      all = Projects.list_projects(org.id)
      assert length(all) == 2

      active_only = Projects.list_projects(org.id, status: "active")
      assert length(active_only) == 1
      assert hd(active_only).name == "Active Project"

      bidding_only = Projects.list_projects(org.id, status: "bidding")
      assert length(bidding_only) == 1
      assert hd(bidding_only).name == "Downtown Office Tower"
    end
  end

  # --- create_project/1 ---

  describe "create_project/1" do
    test "creates project with valid attrs", %{org: org} do
      attrs = %{
        "name" => "Highway Bridge Rehab",
        "organization_id" => org.id,
        "gc_name" => "Big GC Inc"
      }

      assert {:ok, project} = Projects.create_project(attrs)
      assert project.name == "Highway Bridge Rehab"
      assert project.organization_id == org.id
      assert project.gc_name == "Big GC Inc"
      assert project.id != nil
    end

    test "returns error changeset for missing required fields", %{org: _org} do
      assert {:error, %Ecto.Changeset{} = changeset} = Projects.create_project(%{})
      errors = errors_on(changeset)
      assert Map.has_key?(errors, :name)
      assert Map.has_key?(errors, :organization_id)
    end

    test "defaults status to bidding", %{org: org} do
      {:ok, project} =
        Projects.create_project(%{
          "name" => "New Build",
          "organization_id" => org.id
        })

      assert project.status == "bidding"
    end

    test "rejects invalid status values", %{org: org} do
      attrs = %{
        "name" => "Bad Status Project",
        "organization_id" => org.id,
        "status" => "imaginary"
      }

      assert {:error, %Ecto.Changeset{} = changeset} = Projects.create_project(attrs)
      errors = errors_on(changeset)
      assert Map.has_key?(errors, :status)
    end

    test "rejects negative contract_amount", %{org: org} do
      attrs = %{
        "name" => "Neg Amount",
        "organization_id" => org.id,
        "contract_amount" => "-1000"
      }

      assert {:error, changeset} = Projects.create_project(attrs)
      assert %{contract_amount: _} = errors_on(changeset)
    end
  end

  # --- add_member/3 ---

  describe "add_member/3" do
    test "adds a member to a project", %{org: org, user: user} do
      project = create_project!(org)

      assert {:ok, member} = Projects.add_member(project.id, user.id)
      assert member.project_id == project.id
      assert member.user_id == user.id
      assert member.id != nil
    end

    test "uses default role member", %{org: org, user: user} do
      project = create_project!(org)

      {:ok, member} = Projects.add_member(project.id, user.id)
      assert member.role == "member"
    end

    test "accepts custom role", %{org: org, user: user} do
      project = create_project!(org)

      {:ok, member} = Projects.add_member(project.id, user.id, "superintendent")
      assert member.role == "superintendent"
    end

    test "rejects duplicate membership", %{org: org, user: user} do
      project = create_project!(org)

      assert {:ok, _} = Projects.add_member(project.id, user.id)
      assert {:error, %Ecto.Changeset{}} = Projects.add_member(project.id, user.id)
    end
  end

  # --- create_change_order/1 ---

  describe "create_change_order/1" do
    test "creates change order with valid attrs", %{org: org, user: user} do
      project = create_project!(org)

      attrs = %{
        "title" => "Add electrical outlet",
        "description" => "Owner requested additional outlet in room 204",
        "project_id" => project.id,
        "created_by_user_id" => user.id
      }

      assert {:ok, co} = Projects.create_change_order(attrs)
      assert co.title == "Add electrical outlet"
      assert co.description == "Owner requested additional outlet in room 204"
      assert co.project_id == project.id
      assert co.created_by_user_id == user.id
      assert co.id != nil
    end

    test "auto-assigns sequential co_number", %{org: org, user: user} do
      project = create_project!(org)

      base_attrs = %{
        "project_id" => project.id,
        "created_by_user_id" => user.id,
        "description" => "Change order description"
      }

      {:ok, co1} = Projects.create_change_order(Map.put(base_attrs, "title", "CO 1"))
      {:ok, co2} = Projects.create_change_order(Map.put(base_attrs, "title", "CO 2"))
      {:ok, co3} = Projects.create_change_order(Map.put(base_attrs, "title", "CO 3"))

      assert co1.co_number == "001"
      assert co2.co_number == "002"
      assert co3.co_number == "003"
    end

    test "preserves explicitly provided co_number", %{org: org, user: user} do
      project = create_project!(org)

      attrs = %{
        "title" => "Explicit CO",
        "description" => "Has explicit number",
        "project_id" => project.id,
        "created_by_user_id" => user.id,
        "co_number" => "042"
      }

      {:ok, co} = Projects.create_change_order(attrs)
      assert co.co_number == "042"
    end

    test "returns error for missing required fields", %{org: _org} do
      assert {:error, %Ecto.Changeset{} = changeset} = Projects.create_change_order(%{})
      errors = errors_on(changeset)
      assert Map.has_key?(errors, :title)
      assert Map.has_key?(errors, :project_id)
      assert Map.has_key?(errors, :created_by_user_id)
    end

    test "rejects negative amount", %{org: org, user: user} do
      project = create_project!(org)

      attrs = %{
        "title" => "Neg CO",
        "project_id" => project.id,
        "created_by_user_id" => user.id,
        "amount" => "-500"
      }

      assert {:error, changeset} = Projects.create_change_order(attrs)
      assert %{amount: _} = errors_on(changeset)
    end
  end

  # --- create_rfi/1 ---

  describe "create_rfi/1" do
    test "creates RFI with valid attrs", %{org: org, user: user} do
      project = create_project!(org)

      attrs = %{
        "subject" => "Beam size clarification",
        "question" => "Drawing S-201 shows W14x22 but spec calls for W14x30. Which governs?",
        "project_id" => project.id,
        "created_by_user_id" => user.id
      }

      assert {:ok, rfi} = Projects.create_rfi(attrs)
      assert rfi.subject == "Beam size clarification"

      assert rfi.question ==
               "Drawing S-201 shows W14x22 but spec calls for W14x30. Which governs?"

      assert rfi.project_id == project.id
      assert rfi.created_by_user_id == user.id
      assert rfi.status == "open"
      assert rfi.priority == "normal"
      assert rfi.id != nil
    end

    test "auto-assigns sequential rfi_number", %{org: org, user: user} do
      project = create_project!(org)

      base_attrs = %{
        "project_id" => project.id,
        "created_by_user_id" => user.id,
        "question" => "What is the spec?"
      }

      {:ok, rfi1} =
        Projects.create_rfi(Map.put(base_attrs, "subject", "RFI 1"))

      {:ok, rfi2} =
        Projects.create_rfi(Map.put(base_attrs, "subject", "RFI 2"))

      assert rfi1.rfi_number == "001"
      assert rfi2.rfi_number == "002"
    end

    test "returns error for missing required fields", %{org: _org} do
      assert {:error, %Ecto.Changeset{} = changeset} = Projects.create_rfi(%{})
      errors = errors_on(changeset)
      assert Map.has_key?(errors, :subject)
      assert Map.has_key?(errors, :question)
      assert Map.has_key?(errors, :project_id)
      assert Map.has_key?(errors, :created_by_user_id)
    end
  end
end
