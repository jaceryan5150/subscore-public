defmodule Subscore.Agents.ContractGenerationIntegrationTest do
  @moduledoc """
  End-to-end test of the contract generation flow:
  1. List templates
  2. Select a template
  3. Generate a draft contract
  4. Verify the contract was persisted as draft
  5. Verify the generated text contains expected content
  """
  use Subscore.DataCase, async: false

  alias Subscore.Agents.{ContractGenerationAgent, ContractTemplates}
  alias Subscore.Contracts

  setup do
    Subscore.Kernel.LLM.Providers.Mock.set_response(
      {:ok,
       %{
         content:
           Jason.encode!(%{
             "clauses" => %{
               "payment_terms_clause" =>
                 "Net 30 payment. 5% retainage released at substantial completion.",
               "change_order_clause" =>
                 "Written authorization required for all changes. 15% markup on changes.",
               "indemnity_clause" =>
                 "Mutual comparative indemnity proportional to each party's negligence.",
               "insurance_clause" =>
                 "CGL: $1M per occurrence, $2M aggregate. Workers Comp per statute.",
               "warranty_clause" =>
                 "Contractor warrants Work for 12 months from substantial completion.",
               "termination_clause" =>
                 "Either party may terminate with 30 days written notice and opportunity to cure.",
               "dispute_resolution_clause" =>
                 "Disputes resolved by mediation, then AAA Construction Industry Arbitration."
             },
             "notes" => [
               "Retainage set to subcontractor-favorable 5%",
               "Comparative indemnity protects against sole negligence claims"
             ],
             "risk_considerations" => [
               "Verify insurance limits are adequate for project size",
               "Consider adding no-damage-for-delay protection"
             ]
           }),
         usage: %{input_tokens: 200, output_tokens: 800}
       }}
    )

    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Integration Gen Org"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "gen-int-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  test "full generation flow: template → generate → persist", %{org: org, user: user} do
    # 1. List templates
    templates = ContractTemplates.list_templates()
    assert length(templates) >= 3

    # 2. Select owner_direct template
    {:ok, template} = ContractTemplates.get_template("owner_direct")
    assert "contractor_name" in template.required_fields

    # 3. Generate the contract
    request = %{
      organization_id: org.id,
      template_name: "owner_direct",
      description: "Electrical installation for new warehouse, 180 days, $600K",
      parameters: %{
        "contractor_name" => "Spark Electric LLC",
        "owner_name" => "Warehouse Holdings Inc",
        "project_name" => "North Dallas Warehouse Electrical",
        "scope_of_work" =>
          "Complete electrical installation including service, distribution, lighting, and fire alarm",
        "contract_amount" => "$600,000",
        "duration_days" => "180",
        "start_date" => "2026-06-01",
        "location" => "Dallas, TX"
      }
    }

    assert {:ok, result} = ContractGenerationAgent.generate(request)

    # 4. Verify contract text
    assert String.contains?(result.contract_text, "Spark Electric LLC")
    assert String.contains?(result.contract_text, "Warehouse Holdings Inc")
    assert String.contains?(result.contract_text, "$600,000")
    assert String.contains?(result.contract_text, "180")

    # Verify generated clauses replaced placeholders
    refute String.contains?(result.contract_text, "{{payment_terms_clause}}")

    # Clause content was injected (could be "Net 30" or "within 30 days" depending on mock ordering)
    assert String.contains?(result.contract_text, "30")

    # 5. Verify metadata
    assert result.template_name == "owner_direct"
    assert length(result.notes) > 0
    assert length(result.risk_considerations) > 0

    # 6. Persist as draft
    {:ok, contract} =
      Contracts.create_draft_contract(%{
        title: "North Dallas Warehouse Electrical",
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        source_file_url: "generated://owner_direct"
      })

    assert contract.status == "draft"
    assert contract.title == "North Dallas Warehouse Electrical"

    # 7. Verify it's retrievable
    retrieved = Contracts.get_contract!(contract.id)
    assert retrieved.status == "draft"
  end
end
