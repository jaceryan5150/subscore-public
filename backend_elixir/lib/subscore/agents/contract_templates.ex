defmodule Subscore.Agents.ContractTemplates do
  @moduledoc """
  Structured contract templates for generation.

  Each template defines the contract type, required input fields,
  and a skeleton document with `{{placeholder}}` variables. The
  generation agent fills these via Claude based on natural language
  input and structured parameters.

  Template types:
  - `owner_direct` — Direct agreement between sub and building owner
  - `sub_to_sub` — Agreement where a sub hires another sub
  - `change_order` — Modification to an existing contract
  """

  @type template :: %{
          name: String.t(),
          display_name: String.t(),
          description: String.t(),
          required_fields: [String.t()],
          optional_fields: [String.t()],
          skeleton: String.t()
        }

  @doc "List all available contract templates."
  @spec list_templates() :: [template()]
  def list_templates, do: Map.values(templates())

  @doc "Get a template by name."
  @spec get_template(String.t()) :: {:ok, template()} | {:error, :not_found}
  def get_template(name) do
    case Map.get(templates(), name) do
      nil -> {:error, :not_found}
      template -> {:ok, template}
    end
  end

  @doc "Fill a template skeleton by replacing `{{key}}` placeholders with values."
  @spec fill_skeleton(template(), map()) :: String.t()
  def fill_skeleton(template, params) do
    Enum.reduce(params, template.skeleton, fn {key, value}, acc ->
      String.replace(acc, "{{#{key}}}", to_string(value))
    end)
  end

  # --- Template Definitions ---

  defp templates do
    %{
      "owner_direct" => owner_direct_template(),
      "sub_to_sub" => sub_to_sub_template(),
      "change_order" => change_order_template()
    }
  end

  defp owner_direct_template do
    %{
      name: "owner_direct",
      display_name: "Owner-Direct Subcontract",
      description:
        "Direct agreement between a specialty contractor and building owner, without a general contractor intermediary.",
      required_fields:
        ~w(contractor_name owner_name project_name scope_of_work contract_amount duration_days start_date location),
      optional_fields: ~w(retainage_percent payment_terms warranty_months insurance_requirements),
      skeleton: """
      SUBCONTRACT AGREEMENT

      This Subcontract Agreement ("Agreement") is entered into as of {{start_date}},
      by and between {{owner_name}} ("Owner") and {{contractor_name}} ("Contractor").

      PROJECT: {{project_name}}
      LOCATION: {{location}}

      ARTICLE 1 — SCOPE OF WORK
      Contractor shall perform the following work: {{scope_of_work}}

      ARTICLE 2 — CONTRACT PRICE
      The Owner shall pay the Contractor the sum of {{contract_amount}} for the
      complete and satisfactory performance of the Work.

      ARTICLE 3 — SCHEDULE
      The Work shall commence on {{start_date}} and shall be substantially
      complete within {{duration_days}} calendar days.

      ARTICLE 4 — PAYMENT TERMS
      {{payment_terms_clause}}

      ARTICLE 5 — CHANGES IN THE WORK
      {{change_order_clause}}

      ARTICLE 6 — INDEMNIFICATION
      {{indemnity_clause}}

      ARTICLE 7 — INSURANCE
      {{insurance_clause}}

      ARTICLE 8 — WARRANTY
      {{warranty_clause}}

      ARTICLE 9 — TERMINATION
      {{termination_clause}}

      ARTICLE 10 — DISPUTE RESOLUTION
      {{dispute_resolution_clause}}

      IN WITNESS WHEREOF, the parties have executed this Agreement.

      ____________________________    ____________________________
      {{owner_name}}                  {{contractor_name}}
      """
    }
  end

  defp sub_to_sub_template do
    %{
      name: "sub_to_sub",
      display_name: "Sub-to-Sub Agreement",
      description:
        "Agreement where a subcontractor hires another specialty contractor for a portion of their scope.",
      required_fields:
        ~w(prime_sub_name sub_sub_name project_name gc_name scope_of_work contract_amount duration_days start_date location),
      optional_fields: ~w(retainage_percent payment_terms warranty_months),
      skeleton: """
      SUB-SUBCONTRACT AGREEMENT

      This Sub-Subcontract Agreement ("Agreement") is entered into as of {{start_date}},
      by and between {{prime_sub_name}} ("Subcontractor") and {{sub_sub_name}} ("Sub-Subcontractor").

      PRIME CONTRACT: General Contractor {{gc_name}}
      PROJECT: {{project_name}}
      LOCATION: {{location}}

      ARTICLE 1 — SCOPE OF WORK
      Sub-Subcontractor shall perform the following portion of Subcontractor's
      work under the Prime Contract: {{scope_of_work}}

      ARTICLE 2 — CONTRACT PRICE
      Subcontractor shall pay Sub-Subcontractor the sum of {{contract_amount}}.

      ARTICLE 3 — SCHEDULE
      Work shall commence on {{start_date}} and complete within {{duration_days}}
      calendar days. Sub-Subcontractor's schedule is subordinate to the Prime
      Contract schedule.

      ARTICLE 4 — FLOW-DOWN PROVISIONS
      {{flow_down_clause}}

      ARTICLE 5 — PAYMENT TERMS
      {{payment_terms_clause}}

      ARTICLE 6 — INDEMNIFICATION
      {{indemnity_clause}}

      ARTICLE 7 — INSURANCE
      {{insurance_clause}}

      ARTICLE 8 — WARRANTY
      {{warranty_clause}}

      ARTICLE 9 — TERMINATION
      {{termination_clause}}

      ARTICLE 10 — DISPUTE RESOLUTION
      {{dispute_resolution_clause}}

      IN WITNESS WHEREOF, the parties have executed this Agreement.

      ____________________________    ____________________________
      {{prime_sub_name}}              {{sub_sub_name}}
      """
    }
  end

  defp change_order_template do
    %{
      name: "change_order",
      display_name: "Change Order",
      description:
        "Modification to an existing contract — adds, removes, or changes scope, price, or schedule.",
      required_fields:
        ~w(change_order_number original_contract_ref contractor_name owner_or_gc_name description_of_change cost_impact schedule_impact_days),
      optional_fields: ~w(reason justification),
      skeleton: """
      CHANGE ORDER

      Change Order No.: {{change_order_number}}
      Original Contract: {{original_contract_ref}}
      Date: {{date}}

      FROM: {{contractor_name}}
      TO: {{owner_or_gc_name}}

      DESCRIPTION OF CHANGE:
      {{description_of_change}}

      COST IMPACT: {{cost_impact}}
      SCHEDULE IMPACT: {{schedule_impact_days}} calendar days

      JUSTIFICATION:
      {{justification_clause}}

      This Change Order, when signed by both parties, becomes part of the
      original Contract. All other terms and conditions remain unchanged.

      ACCEPTED:

      ____________________________    ____________________________
      {{owner_or_gc_name}}            {{contractor_name}}
      Date: __________                Date: __________
      """
    }
  end
end
