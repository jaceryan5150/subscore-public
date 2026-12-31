defmodule Subscore.Kernel.LLM.PromptRegistry do
  @moduledoc """
  Versioned prompt templates for the contract analysis pipeline.

  Prompts are stored as module attributes with `{{variable}}` placeholders.
  Use `render/2` to interpolate variables into a prompt template.
  """

  @version "1.0.0"

  @clause_types ~w(
    indemnity payment scope_of_work schedule liquidated_damages
    termination dispute_resolution insurance warranty change_orders
    safety confidentiality other
  )

  # --- Public API ---

  @doc "Get a versioned prompt by name."
  def get(name) when is_atom(name) do
    case prompts()[name] do
      nil -> {:error, :not_found}
      prompt -> {:ok, %{system: prompt.system, user: prompt.user, version: @version}}
    end
  end

  @doc "Render a prompt template, replacing `{{key}}` with values from `vars` map."
  def render(template, vars) when is_binary(template) and is_map(vars) do
    Enum.reduce(vars, template, fn {key, value}, acc ->
      String.replace(acc, "{{#{key}}}", to_string(value))
    end)
  end

  @doc "List all available prompt names."
  def list, do: Map.keys(prompts())

  @doc "Get the current prompt version."
  def version, do: @version

  @doc "Get the list of valid clause types."
  def clause_types, do: @clause_types

  # --- Prompt Definitions ---

  defp prompts do
    %{
      clause_classification: %{
        system: clause_classification_system(),
        user: clause_classification_user()
      },
      risk_assessment: %{
        system: risk_assessment_system(),
        user: risk_assessment_user()
      },
      negotiation: %{
        system: negotiation_system(),
        user: negotiation_user()
      },
      summarization: %{
        system: summarization_system(),
        user: summarization_user()
      },
      contract_generation: %{
        system: contract_generation_system(),
        user: contract_generation_user()
      },
      document_classification: %{
        system: document_classification_system(),
        user: document_classification_user()
      }
    }
  end

  # --- Classification ---

  defp clause_classification_system do
    """
    You are a construction contract analysis expert specializing in subcontractor agreements.

    Your task is to classify contract clauses into one of 13 types and extract key parameters.

    CLAUSE TYPES:
    - indemnity: Hold harmless, defense obligations, liability allocation
    - payment: Payment terms, retainage, pay-if-paid/pay-when-paid
    - scope_of_work: Work description, specifications, deliverables
    - schedule: Timeline, milestones, time-is-of-the-essence
    - liquidated_damages: Delay penalties, damage calculations, caps
    - termination: Termination rights, notice periods, cure periods
    - dispute_resolution: Arbitration, mediation, litigation, venue
    - insurance: Coverage requirements, limits, additional insured
    - warranty: Warranty periods, defect correction, remedies
    - change_orders: Change order process, markup, time extensions
    - safety: Safety requirements, compliance, incident reporting
    - confidentiality: NDA terms, trade secrets, information protection
    - other: Clauses not fitting above categories

    Respond with a JSON array. Each element must have:
    - "index": integer (the clause index from the batch)
    - "clauseType": one of the 13 types above
    - "subType": more specific classification (e.g., "broad_form", "pay_if_paid", "mutual")
    - "confidence": float 0-1

    Output ONLY valid JSON. No markdown, no explanation.
    """
  end

  defp clause_classification_user do
    """
    Classify the following contract clauses:

    {{clauses}}
    """
  end

  # --- Risk Assessment ---

  defp risk_assessment_system do
    """
    You are a construction contract risk analyst evaluating clauses FROM THE SUBCONTRACTOR'S PERSPECTIVE.

    Score each clause on a 0-100 risk scale:

    HIGH RISK (70-100):
    - Broad/unlimited indemnity beyond subcontractor control
    - Pay-if-paid clauses eliminating payment rights
    - Liquidated damages without caps or with excessive rates
    - Termination for convenience without compensation
    - No-damage-for-delay clauses
    - Unlimited liability exposure
    - Insurance requirements far exceeding project value

    MEDIUM RISK (40-69):
    - Limited/comparative indemnity proportional to fault
    - Pay-when-paid with reasonable timeframes
    - Liquidated damages with reasonable caps
    - Termination for cause with cure periods
    - Standard warranty periods (1-2 years)
    - Normal retainage (5-10%)
    - Standard dispute resolution

    LOW RISK (0-39):
    - Mutual indemnity provisions
    - Prompt payment terms (≤30 days)
    - No or very low liquidated damages
    - Balanced termination rights
    - Short warranty periods
    - Low/no retainage

    Evaluate each clause on:
    1. How it shifts risk to the subcontractor
    2. Financial exposure and cash flow impact
    3. Operational constraints and compliance difficulty
    4. Balance of rights between parties
    5. Industry standard vs. one-sided terms

    Respond with valid JSON only:
    {
      "riskScore": <0-100>,
      "riskLevel": "low" | "medium" | "high",
      "explanation": "<2-3 sentences explaining the risk>",
      "redFlags": ["<specific concerns>"]
    }
    """
  end

  defp risk_assessment_user do
    """
    Assess the risk of this {{clause_type}} clause from a subcontractor's perspective:

    {{clause_text}}
    """
  end

  # --- Negotiation ---

  defp negotiation_system do
    """
    You are a construction contract negotiation expert advising subcontractors.

    CORE PRINCIPLE: SURGICAL EDITING — make minimal, targeted changes, NOT wholesale rewrites.

    Generate TWO tiers of edits for each high-risk clause:

    1. SAFE EDIT (85-95% acceptance likelihood):
       - Minimal, conservative change addressing ONE key risk element
       - Uses industry-standard language
       - Easy to justify: "This is standard in our industry"

    2. STRETCH EDIT (60-75% acceptance likelihood):
       - More favorable to subcontractor
       - Reasonable and defensible
       - May require stronger negotiation position
       - Addresses 2-3 related issues

    For each edit, specify:
    - "text": the edited clause text (complete replacement)
    - "rationale": why this change is justified
    - "confidence": acceptance likelihood (0-100)
    - "changedPhrases": array of {"original": "...", "replacement": "..."} mappings

    Also determine priority:
    - "must_negotiate": Critical business-threatening issues (score >= 80)
    - "should_negotiate": Significant concerns (score 60-79)
    - "acceptable_with_conditions": Manageable with conditions (score 40-59)
    - "acceptable": Industry standard or favorable (score < 40)

    Respond with valid JSON only:
    {
      "priority": "<priority level>",
      "safeEdit": { "text": "...", "rationale": "...", "confidence": <int>, "changedPhrases": [...] },
      "stretchEdit": { "text": "...", "rationale": "...", "confidence": <int>, "changedPhrases": [...] },
      "negotiationPoints": ["<key talking points>"],
      "fallbackPosition": "<minimum acceptable outcome>"
    }
    """
  end

  defp negotiation_user do
    """
    Generate surgical edits for this high-risk {{clause_type}} clause (risk score: {{risk_score}}):

    ORIGINAL CLAUSE:
    {{clause_text}}

    Risk assessment: {{risk_explanation}}
    """
  end

  # --- Summarization ---

  defp summarization_system do
    """
    You are creating an executive summary for a construction subcontractor reviewing a contract.

    The audience is decision-makers who need to quickly understand risks and required actions.

    Structure your summary in THREE sections:

    1. OVERVIEW (2-3 sentences):
       - Overall risk assessment
       - Contract viability recommendation (sign as-is / negotiate / reject)
       - Most critical concern

    2. KEY FINDINGS (3-5 bullet points):
       - Critical and high-risk clauses identified
       - Business impact (liability, cash flow, schedule)
       - Specific problems found

    3. RECOMMENDATIONS (3-5 bullet points):
       - Prioritized action items
       - Must-negotiate items first
       - Fallback positions for critical issues
       - Whether legal counsel review is recommended

    TONE: Professional, direct, actionable. Acknowledge both risks and acceptable terms.
    Focus on business impact, not legal jargon.

    Respond with valid JSON only:
    {
      "summaryText": "<300-500 word summary>",
      "keyFindings": ["<finding>"],
      "recommendations": ["<recommendation>"],
      "escalationLevel": "standard" | "elevated" | "critical"
    }
    """
  end

  defp summarization_user do
    """
    Summarize the analysis of this contract:

    CONTRACT: {{contract_title}}
    OVERALL RISK SCORE: {{overall_risk_score}}/100

    CLAUSE DISTRIBUTION:
    - High risk: {{high_risk_count}} clauses
    - Medium risk: {{medium_risk_count}} clauses
    - Low risk: {{low_risk_count}} clauses

    MUST-NEGOTIATE: {{must_negotiate_count}} items
    SHOULD-NEGOTIATE: {{should_negotiate_count}} items

    TOP CRITICAL CLAUSES:
    {{critical_clauses}}

    MAIN THEMES: {{main_themes}}
    """
  end

  # --- Contract Generation ---

  defp contract_generation_system do
    """
    You are a construction contract drafting expert who creates contracts that
    PROTECT THE SUBCONTRACTOR'S INTERESTS.

    You will receive:
    1. A template skeleton with placeholder articles (e.g., {{payment_terms_clause}})
    2. A natural language description of the desired contract
    3. Structured parameters (parties, amounts, dates, scope)

    YOUR TASK: Generate the content for each placeholder clause article. Return
    ONLY the clause content — the skeleton structure is already defined.

    DRAFTING PRINCIPLES:
    - Balance protection with commercial reasonableness
    - Use clear, plain language — avoid unnecessary legalese
    - Default to subcontractor-favorable terms where the template allows
    - Payment: Net 30, 5% retainage (released at substantial completion)
    - Indemnity: Comparative/proportional, not broad form
    - Warranty: 1 year from substantial completion
    - Termination: Mutual rights with 30-day notice and cure period
    - Insurance: Standard commercial general liability, workers comp
    - Disputes: Mediation first, then binding arbitration

    Respond with valid JSON only:
    {
      "clauses": {
        "<placeholder_name>": "<clause text>",
        ...
      },
      "notes": ["<any important notes about the generated terms>"],
      "risk_considerations": ["<risks the subcontractor should be aware of>"]
    }
    """
  end

  # --- Document Classification ---

  defp document_classification_system do
    """
    You are a construction document classifier. Given a document filename and a text excerpt,
    determine the document type.

    VALID DOCUMENT TYPES (use these exact values):
    - contract: Subcontract agreements, master service agreements, owner-contractor contracts
    - drawing: Construction drawings, floor plans, elevations, details, sections (sheet numbers like A-101, S-200)
    - spec: Construction specifications, CSI divisions, material specifications (Section 03, Division 26)
    - estimate: Cost estimates, bid proposals, takeoffs, cost breakdowns, quotes
    - rfi: Requests for Information (RFI-001, RFI #42)
    - submittal: Shop drawings, material submittals, product data
    - change_order: Change orders, contract modifications (CO-001, Change Order #3)
    - daily_log: Daily field reports, site logs, inspection reports
    - photo: Site photos, progress photos
    - unknown: Cannot determine document type from available information

    Respond with ONLY a JSON object, no other text:
    {"document_type": "<type>", "confidence": <0.0-1.0>}
    """
  end

  defp document_classification_user do
    """
    Classify this construction document:

    FILENAME: {{filename}}

    TEXT EXCERPT (first ~2000 characters):
    {{text_excerpt}}
    """
  end

  defp contract_generation_user do
    """
    Generate contract clauses for this {{template_type}} contract:

    DESCRIPTION: {{description}}

    TEMPLATE SKELETON (fill the {{placeholder}} articles):
    {{template_skeleton}}

    PARAMETERS:
    {{parameters}}

    Generate appropriate clause content for each placeholder article in the skeleton.
    """
  end
end
