defmodule Subscore.Agents.ContractTemplatesTest do
  use ExUnit.Case, async: true

  alias Subscore.Agents.ContractTemplates

  describe "list_templates/0" do
    test "returns all available template types" do
      templates = ContractTemplates.list_templates()
      assert is_list(templates)
      assert length(templates) >= 3

      names = Enum.map(templates, & &1.name)
      assert "owner_direct" in names
      assert "sub_to_sub" in names
      assert "change_order" in names
    end

    test "each template has required fields" do
      for template <- ContractTemplates.list_templates() do
        assert is_binary(template.name)
        assert is_binary(template.display_name)
        assert is_binary(template.description)
        assert is_list(template.required_fields)
        assert is_binary(template.skeleton)
        assert length(template.required_fields) > 0
      end
    end
  end

  describe "get_template/1" do
    test "returns template for valid name" do
      assert {:ok, template} = ContractTemplates.get_template("owner_direct")
      assert template.name == "owner_direct"
      assert String.contains?(template.skeleton, "{{")
    end

    test "returns error for unknown name" do
      assert {:error, :not_found} = ContractTemplates.get_template("nonexistent")
    end
  end

  describe "fill_skeleton/2" do
    test "replaces placeholders with values" do
      {:ok, template} = ContractTemplates.get_template("owner_direct")

      params = %{
        "contractor_name" => "ABC Electrical",
        "owner_name" => "Smith Properties",
        "project_name" => "Downtown Office Renovation",
        "scope_of_work" => "Complete electrical installation",
        "contract_amount" => "$450,000",
        "duration_days" => "120",
        "start_date" => "2026-04-01",
        "location" => "Dallas, TX"
      }

      filled = ContractTemplates.fill_skeleton(template, params)
      assert String.contains?(filled, "ABC Electrical")
      assert String.contains?(filled, "Downtown Office Renovation")
      refute String.contains?(filled, "{{contractor_name}}")
    end
  end
end
