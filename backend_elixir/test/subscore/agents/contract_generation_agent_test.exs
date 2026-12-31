defmodule Subscore.Agents.ContractGenerationAgentTest do
  use Subscore.DataCase, async: true

  alias Subscore.Agents.ContractGenerationAgent

  @mock_clauses %{
    "payment_terms_clause" =>
      "Owner shall pay Contractor within 30 days of receipt of invoice. Retainage of 5% shall be withheld and released upon substantial completion.",
    "change_order_clause" =>
      "No changes shall be made without written Change Order signed by both parties. Contractor markup on changes: 15% overhead and profit.",
    "indemnity_clause" =>
      "Each party shall indemnify the other to the extent of their own negligence or willful misconduct.",
    "insurance_clause" =>
      "Contractor shall maintain Commercial General Liability of $1,000,000 per occurrence, Workers Compensation per statutory requirements.",
    "warranty_clause" =>
      "Contractor warrants the Work for 12 months from the date of substantial completion.",
    "termination_clause" =>
      "Either party may terminate with 30 days written notice. Contractor shall be paid for Work completed plus reasonable demobilization costs.",
    "dispute_resolution_clause" =>
      "Disputes shall first be submitted to mediation. If unresolved within 60 days, binding arbitration per AAA Construction Rules."
  }

  setup do
    mock_response =
      Jason.encode!(%{
        "clauses" => @mock_clauses,
        "notes" => ["Standard subcontractor-favorable terms applied"],
        "risk_considerations" => ["Ensure insurance limits match project requirements"]
      })

    Subscore.Kernel.LLM.Providers.Mock.set_response(
      {:ok, %{content: mock_response, usage: %{input_tokens: 100, output_tokens: 500}}}
    )

    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Gen Test Org"})

    %{org: org}
  end

  describe "generate/1" do
    test "generates a draft contract from template + description", %{org: org} do
      request = %{
        organization_id: org.id,
        template_name: "owner_direct",
        description: "HVAC installation for a new office building, $450K, 120 days",
        parameters: %{
          "contractor_name" => "ABC Mechanical",
          "owner_name" => "Smith Properties LLC",
          "project_name" => "Downtown Office HVAC",
          "scope_of_work" =>
            "Complete HVAC installation including ductwork, equipment, and controls",
          "contract_amount" => "$450,000",
          "duration_days" => "120",
          "start_date" => "2026-04-01",
          "location" => "Dallas, TX"
        }
      }

      assert {:ok, result} = ContractGenerationAgent.generate(request)

      # Returns the filled contract text
      assert is_binary(result.contract_text)
      assert String.contains?(result.contract_text, "ABC Mechanical")
      assert String.contains?(result.contract_text, "Smith Properties LLC")
      assert String.contains?(result.contract_text, "$450,000")

      # Clause placeholders were replaced with generated content
      refute String.contains?(result.contract_text, "{{payment_terms_clause}}")
      assert String.contains?(result.contract_text, "within 30 days")

      # Returns generated clause content
      assert is_map(result.generated_clauses)
      assert Map.has_key?(result.generated_clauses, "payment_terms_clause")

      # Returns metadata
      assert result.template_name == "owner_direct"
      assert is_list(result.notes)
      assert is_list(result.risk_considerations)
    end

    test "returns error for unknown template" do
      assert {:error, :template_not_found} =
               ContractGenerationAgent.generate(%{
                 organization_id: Ecto.UUID.generate(),
                 template_name: "nonexistent",
                 description: "test",
                 parameters: %{}
               })
    end
  end
end
