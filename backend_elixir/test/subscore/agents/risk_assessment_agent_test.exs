defmodule Subscore.Agents.RiskAssessmentAgentTest do
  use ExUnit.Case, async: false

  alias Subscore.Agents.RiskAssessmentAgent
  alias Subscore.Kernel.LLM.Providers.Mock

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)

    clauses = [
      %{
        index: 0,
        clause_type: "indemnity",
        sub_type: "broad_form",
        text: "The Contractor shall indemnify and hold harmless the Owner from all claims."
      },
      %{
        index: 1,
        clause_type: "payment",
        sub_type: "retainage",
        text: "Payment shall be made within 30 days. Retainage of 10%."
      },
      %{
        index: 2,
        clause_type: "termination",
        sub_type: "for_cause",
        text: "Either party may terminate for cause upon 30 days notice."
      }
    ]

    state = %{
      context: %{analysis_id: "a1", contract_id: "c1", organization_id: "org1", user_id: "u1"},
      contract: %{id: "c1", title: "Test", source_file_url: "", raw_text: ""},
      clauses: clauses,
      analysis: %{
        overall_risk_score: nil,
        overall_risk_level: nil,
        summary_text: nil,
        main_themes: [],
        escalation_level: nil
      },
      system: %{current_agent: :clause_typing, errors: []}
    }

    {:ok, state: state}
  end

  test "run/1 scores clauses via LLM and calculates overall risk", %{state: state} do
    Mock.set_response(fn opts ->
      {score, level, explanation} =
        cond do
          String.contains?(opts.user_prompt, "indemnity") ->
            {82, "high", "Broad indemnity shifts significant risk to sub."}

          String.contains?(opts.user_prompt, "payment") ->
            {45, "medium", "Standard payment terms with retainage."}

          true ->
            {30, "low", "Balanced termination with mutual rights."}
        end

      {:ok,
       %{
         content:
           Jason.encode!(%{
             "riskScore" => score,
             "riskLevel" => level,
             "explanation" => explanation,
             "redFlags" => []
           }),
         usage: %{input_tokens: 200, output_tokens: 80}
       }}
    end)

    assert {:ok, updated} = RiskAssessmentAgent.run(state)
    assert length(updated.clauses) == 3

    [c0, c1, c2] = updated.clauses
    assert c0.llm_risk_score == 82
    assert c0.llm_risk_level == "high"
    assert c1.llm_risk_score == 45
    assert c2.llm_risk_score == 30

    # adjusted_risk_score should equal llm_risk_score in Phase 1
    assert c0.adjusted_risk_score == 82

    # Overall risk score should be calculated
    assert is_integer(updated.analysis.overall_risk_score)
    assert updated.analysis.overall_risk_score > 0
    assert updated.analysis.overall_risk_level in ["low", "medium", "high"]
    assert updated.system.current_agent == :risk_assessment
  end

  test "run/1 uses fallback scoring on LLM error", %{state: state} do
    Mock.set_response({:error, :timeout})

    assert {:ok, updated} = RiskAssessmentAgent.run(state)
    assert length(updated.clauses) == 3

    [c0, c1, _c2] = updated.clauses
    # Indemnity should get high fallback risk
    assert c0.llm_risk_score == 75
    assert c0.llm_risk_level == "high"
    # Payment gets medium
    assert c1.llm_risk_score == 55
    assert c1.llm_risk_level == "medium"
  end

  test "calculate_overall_score/1 applies weighted average" do
    clauses = [
      # high weight (2x)
      %{llm_risk_score: 80},
      # medium weight (1x)
      %{llm_risk_score: 50},
      # low weight (0.5x)
      %{llm_risk_score: 20}
    ]

    score = RiskAssessmentAgent.calculate_overall_score(clauses)
    # (80*2 + 50*1 + 20*0.5) / (2+1+0.5) = (160+50+10)/3.5 = 62.86 -> 63
    assert score == 63
  end

  test "score_to_level/1 maps correctly" do
    assert RiskAssessmentAgent.score_to_level(85) == "high"
    assert RiskAssessmentAgent.score_to_level(70) == "high"
    assert RiskAssessmentAgent.score_to_level(55) == "medium"
    assert RiskAssessmentAgent.score_to_level(40) == "medium"
    assert RiskAssessmentAgent.score_to_level(25) == "low"
    assert RiskAssessmentAgent.score_to_level(0) == "low"
  end
end
