defmodule Subscore.EstimatingTest do
  use Subscore.DataCase, async: true

  alias Subscore.Accounts
  alias Subscore.Estimating
  alias Subscore.Estimating.{Estimate, EstimateSection, EstimateLineItem}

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

  defp valid_estimate_attrs(org, user, overrides \\ %{}) do
    Map.merge(
      %{
        "name" => "Office Tower Electrical",
        "organization_id" => org.id,
        "created_by_user_id" => user.id
      },
      overrides
    )
  end

  defp create_estimate!(org, user, overrides \\ %{}) do
    {:ok, estimate} = Estimating.create_estimate(valid_estimate_attrs(org, user, overrides))
    estimate
  end

  defp create_section!(estimate, name) do
    %EstimateSection{}
    |> EstimateSection.create_changeset(%{
      "name" => name,
      "estimate_id" => estimate.id
    })
    |> Repo.insert!()
  end

  # --- list_estimates/2 ---

  describe "list_estimates/2" do
    test "returns estimates for the given org", %{org: org, user: user} do
      create_estimate!(org, user)
      create_estimate!(org, user, %{"name" => "Second Estimate"})

      estimates = Estimating.list_estimates(org.id)
      assert length(estimates) == 2
    end

    test "returns empty list when no estimates exist", %{org: org} do
      assert Estimating.list_estimates(org.id) == []
    end

    test "does not return estimates from other orgs", %{org: _org, user: _user} do
      {:ok, other_org} = Accounts.create_organization(%{name: "Other Sub LLC"})

      {:ok, other_user} =
        Accounts.create_user(%{
          email: "other-#{System.unique_integer()}@subscore.app",
          password: "password123",
          organization_id: other_org.id
        })

      create_estimate!(other_org, other_user)

      {:ok, my_org} = Accounts.create_organization(%{name: "My Sub LLC"})
      assert Estimating.list_estimates(my_org.id) == []
    end

    test "filters by status when provided", %{org: org, user: user} do
      create_estimate!(org, user, %{"name" => "Draft One"})
      create_estimate!(org, user, %{"name" => "In Progress", "status" => "in_progress"})
      create_estimate!(org, user, %{"name" => "Complete", "status" => "complete"})

      drafts = Estimating.list_estimates(org.id, status: "draft")
      assert length(drafts) == 1
      assert hd(drafts).name == "Draft One"

      in_progress = Estimating.list_estimates(org.id, status: "in_progress")
      assert length(in_progress) == 1
      assert hd(in_progress).name == "In Progress"

      complete = Estimating.list_estimates(org.id, status: "complete")
      assert length(complete) == 1
      assert hd(complete).name == "Complete"
    end

    test "respects limit option", %{org: org, user: user} do
      for i <- 1..5 do
        create_estimate!(org, user, %{"name" => "Estimate #{i}"})
      end

      estimates = Estimating.list_estimates(org.id, limit: 3)
      assert length(estimates) == 3
    end

    test "respects offset option", %{org: org, user: user} do
      for i <- 1..5 do
        create_estimate!(org, user, %{"name" => "Estimate #{i}"})
        # Small sleep to ensure distinct created_at ordering
        Process.sleep(10)
      end

      all = Estimating.list_estimates(org.id)
      offset_2 = Estimating.list_estimates(org.id, offset: 2)

      assert length(offset_2) == 3
      assert hd(offset_2).id == Enum.at(all, 2).id
    end

    test "orders by created_at descending", %{org: org, user: user} do
      e1 = create_estimate!(org, user, %{"name" => "First"})
      # Use a 1-second sleep to ensure distinct created_at on remote Neon DB
      Process.sleep(1000)
      e2 = create_estimate!(org, user, %{"name" => "Second"})

      [first_returned, second_returned] = Estimating.list_estimates(org.id)
      assert first_returned.id == e2.id
      assert second_returned.id == e1.id
    end
  end

  # --- create_estimate/1 ---

  describe "create_estimate/1" do
    test "creates estimate with valid attrs", %{org: org, user: user} do
      attrs = valid_estimate_attrs(org, user)
      assert {:ok, %Estimate{} = estimate} = Estimating.create_estimate(attrs)
      assert estimate.name == "Office Tower Electrical"
      assert estimate.organization_id == org.id
      assert estimate.created_by_user_id == user.id
      assert estimate.id != nil
    end

    test "defaults status to draft", %{org: org, user: user} do
      {:ok, estimate} = Estimating.create_estimate(valid_estimate_attrs(org, user))
      assert estimate.status == "draft"
    end

    test "returns error changeset for missing required fields", %{org: _org, user: _user} do
      assert {:error, %Ecto.Changeset{} = changeset} = Estimating.create_estimate(%{})
      errors = errors_on(changeset)
      assert errors[:name]
      assert errors[:organization_id]
      assert errors[:created_by_user_id]
    end

    test "returns error for missing name", %{org: org, user: user} do
      attrs = %{"organization_id" => org.id, "created_by_user_id" => user.id}

      assert {:error, %Ecto.Changeset{} = changeset} = Estimating.create_estimate(attrs)
      assert %{name: _} = errors_on(changeset)
    end

    test "rejects invalid status values", %{org: org, user: user} do
      attrs = valid_estimate_attrs(org, user, %{"status" => "bogus"})
      assert {:error, %Ecto.Changeset{} = changeset} = Estimating.create_estimate(attrs)
      assert %{status: _} = errors_on(changeset)
    end

    test "accepts all valid status values", %{org: org, user: user} do
      for status <- ["draft", "in_progress", "complete"] do
        attrs = valid_estimate_attrs(org, user, %{"name" => "Est #{status}", "status" => status})
        assert {:ok, %Estimate{status: ^status}} = Estimating.create_estimate(attrs)
      end
    end

    test "accepts optional fields", %{org: org, user: user} do
      attrs =
        valid_estimate_attrs(org, user, %{
          "description" => "Full electrical scope",
          "job_name" => "Downtown Office Tower",
          "gc_name" => "ABC General Contractors",
          "overhead_percent" => "10.0",
          "profit_percent" => "8.0",
          "tax_percent" => "6.5"
        })

      assert {:ok, %Estimate{} = estimate} = Estimating.create_estimate(attrs)
      assert estimate.description == "Full electrical scope"
      assert estimate.job_name == "Downtown Office Tower"
      assert estimate.gc_name == "ABC General Contractors"
      assert Decimal.eq?(estimate.overhead_percent, Decimal.new("10.0"))
    end

    test "rejects overhead_percent >= 100", %{org: org, user: user} do
      attrs = valid_estimate_attrs(org, user, %{"overhead_percent" => "100"})
      assert {:error, changeset} = Estimating.create_estimate(attrs)
      assert %{overhead_percent: _} = errors_on(changeset)
    end

    test "rejects negative profit_percent", %{org: org, user: user} do
      attrs = valid_estimate_attrs(org, user, %{"profit_percent" => "-1"})
      assert {:error, changeset} = Estimating.create_estimate(attrs)
      assert %{profit_percent: _} = errors_on(changeset)
    end
  end

  # --- add_line_item/2 ---

  describe "add_line_item/2" do
    test "adds a line item to an existing estimate", %{org: org, user: user} do
      estimate = create_estimate!(org, user)

      attrs = %{
        "description" => "12/2 Romex Wire",
        "quantity" => "500",
        "uom" => "LF",
        "material_unit_cost" => "0.45",
        "material_total" => "225.00"
      }

      assert {:ok, %EstimateLineItem{} = line_item} =
               Estimating.add_line_item(estimate.id, attrs)

      assert line_item.description == "12/2 Romex Wire"
      assert line_item.estimate_id == estimate.id
      assert line_item.uom == "LF"
    end

    test "auto-injects estimate_id into attrs", %{org: org, user: user} do
      estimate = create_estimate!(org, user)

      attrs = %{"description" => "Conduit 3/4 EMT"}

      assert {:ok, %EstimateLineItem{} = line_item} =
               Estimating.add_line_item(estimate.id, attrs)

      assert line_item.estimate_id == estimate.id
    end

    test "returns error for missing description", %{org: org, user: user} do
      estimate = create_estimate!(org, user)

      assert {:error, %Ecto.Changeset{} = changeset} =
               Estimating.add_line_item(estimate.id, %{})

      assert %{description: _} = errors_on(changeset)
    end

    test "accepts section_id to associate with a section", %{org: org, user: user} do
      estimate = create_estimate!(org, user)
      section = create_section!(estimate, "Rough-In")

      attrs = %{
        "description" => "Junction Box",
        "section_id" => section.id
      }

      assert {:ok, %EstimateLineItem{} = line_item} =
               Estimating.add_line_item(estimate.id, attrs)

      assert line_item.section_id == section.id
    end

    test "rejects negative material_total", %{org: org, user: user} do
      estimate = create_estimate!(org, user)

      attrs = %{"description" => "Wire", "material_total" => "-10"}

      assert {:error, changeset} = Estimating.add_line_item(estimate.id, attrs)
      assert %{material_total: _} = errors_on(changeset)
    end
  end

  # --- recalculate_totals/1 ---

  describe "recalculate_totals/1" do
    test "recalculates section totals from line items", %{org: org, user: user} do
      estimate = create_estimate!(org, user)
      section = create_section!(estimate, "Rough-In")

      # Add two line items to the section
      {:ok, _li1} =
        Estimating.add_line_item(estimate.id, %{
          "description" => "Wire",
          "section_id" => section.id,
          "material_total" => "100.00",
          "labor_total" => "200.00",
          "equipment_total" => "0",
          "subcontract_total" => "0",
          "other_total" => "50.00"
        })

      {:ok, _li2} =
        Estimating.add_line_item(estimate.id, %{
          "description" => "Conduit",
          "section_id" => section.id,
          "material_total" => "150.00",
          "labor_total" => "300.00",
          "equipment_total" => "25.00",
          "subcontract_total" => "0",
          "other_total" => "0"
        })

      assert {:ok, _updated_estimate} = Estimating.recalculate_totals(estimate.id)

      # Reload the section to check totals
      updated_section = Repo.get!(EstimateSection, section.id)

      assert Decimal.eq?(updated_section.material_total, Decimal.new("250"))
      assert Decimal.eq?(updated_section.labor_total, Decimal.new("500"))
      assert Decimal.eq?(updated_section.equipment_total, Decimal.new("25"))
      assert Decimal.eq?(updated_section.subcontract_total, Decimal.new("0"))
      assert Decimal.eq?(updated_section.other_total, Decimal.new("50"))
      assert Decimal.eq?(updated_section.section_total, Decimal.new("825"))
    end

    test "recalculates estimate grand total with markup percentages", %{org: org, user: user} do
      estimate =
        create_estimate!(org, user, %{
          "overhead_percent" => "10",
          "profit_percent" => "5",
          "tax_percent" => "5"
        })

      section = create_section!(estimate, "Main")

      {:ok, _li} =
        Estimating.add_line_item(estimate.id, %{
          "description" => "All work",
          "section_id" => section.id,
          "material_total" => "1000.00"
        })

      assert {:ok, updated_estimate} = Estimating.recalculate_totals(estimate.id)

      # Subtotal = section_total = 1000
      # markup = 1000 * (10 + 5 + 5) / 100 = 1000 * 0.20 = 200
      # grand_total = 1000 + 200 = 1200
      assert Decimal.eq?(updated_estimate.subtotal, Decimal.new("1000"))
      assert Decimal.eq?(updated_estimate.markup_total, Decimal.new("200"))
      assert Decimal.eq?(updated_estimate.grand_total, Decimal.new("1200"))
    end

    test "handles empty sections with zero totals", %{org: org, user: user} do
      estimate = create_estimate!(org, user)
      _section = create_section!(estimate, "Empty Section")

      assert {:ok, updated_estimate} = Estimating.recalculate_totals(estimate.id)

      # Section with no line items should have zero totals
      assert Decimal.eq?(updated_estimate.subtotal, Decimal.new("0"))
      assert Decimal.eq?(updated_estimate.markup_total, Decimal.new("0"))
      assert Decimal.eq?(updated_estimate.grand_total, Decimal.new("0"))
    end

    test "handles multiple sections", %{org: org, user: user} do
      estimate =
        create_estimate!(org, user, %{
          "overhead_percent" => "0",
          "profit_percent" => "0",
          "tax_percent" => "0"
        })

      section_a = create_section!(estimate, "Rough-In")
      section_b = create_section!(estimate, "Finish")

      {:ok, _} =
        Estimating.add_line_item(estimate.id, %{
          "description" => "Wire",
          "section_id" => section_a.id,
          "material_total" => "400.00",
          "labor_total" => "600.00"
        })

      {:ok, _} =
        Estimating.add_line_item(estimate.id, %{
          "description" => "Fixtures",
          "section_id" => section_b.id,
          "material_total" => "800.00",
          "labor_total" => "200.00"
        })

      assert {:ok, updated_estimate} = Estimating.recalculate_totals(estimate.id)

      # section_a total = 400 + 600 = 1000
      # section_b total = 800 + 200 = 1000
      # subtotal = 2000, markup = 0, grand = 2000
      assert Decimal.eq?(updated_estimate.subtotal, Decimal.new("2000"))
      assert Decimal.eq?(updated_estimate.grand_total, Decimal.new("2000"))
    end

    test "handles estimate with no sections", %{org: org, user: user} do
      estimate = create_estimate!(org, user)

      assert {:ok, updated_estimate} = Estimating.recalculate_totals(estimate.id)

      assert Decimal.eq?(updated_estimate.subtotal, Decimal.new("0"))
      assert Decimal.eq?(updated_estimate.grand_total, Decimal.new("0"))
    end
  end
end
