defmodule Subscore.Agents.NegotiationAgentTest do
  use ExUnit.Case, async: false

  alias Subscore.Agents.NegotiationAgent
  alias Subscore.Kernel.LLM.Providers.Mock

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)

    clauses = [
      %{
        index: 0,
        clause_type: "indemnity",
        text: "Broad indemnity clause.",
        llm_risk_score: 85,
        llm_risk_level: "high",
        adjusted_risk_score: 85,
        adjusted_risk_level: "high",
        llm_explanation: "Broad form indemnity."
      },
      %{
        index: 1,
        clause_type: "payment",
        text: "Payment within 30 days.",
        llm_risk_score: 45,
        llm_risk_level: "medium",
        adjusted_risk_score: 45,
        adjusted_risk_level: "medium",
        llm_explanation: "Standard terms."
      },
      %{
        index: 2,
        clause_type: "liquidated_damages",
        text: "LD at $5000/day no cap.",
        llm_risk_score: 78,
        llm_risk_level: "high",
        adjusted_risk_score: 78,
        adjusted_risk_level: "high",
        llm_explanation: "Uncapped LDs."
      }
    ]

    state = %{
      context: %{analysis_id: "a1", contract_id: "c1", organization_id: "org1", user_id: "u1"},
      contract: %{id: "c1", title: "Test", source_file_url: "", raw_text: ""},
      clauses: clauses,
      analysis: %{
        overall_risk_score: 65,
        overall_risk_level: "medium",
        summary_text: nil,
        main_themes: [],
        escalation_level: nil
      },
      system: %{current_agent: :risk_assessment, errors: []}
    }

    {:ok, state: state}
  end

  test "run/1 generates edits for high-risk clauses only", %{state: state} do
    Mock.set_response(fn _opts ->
      {:ok,
       %{
         content:
           Jason.encode!(%{
             "priority" => "must_negotiate",
             "safeEdit" => %{
               "text" => "Modified clause text (safe).",
               "rationale" => "Adds standard limitation.",
               "confidence" => 90,
               "changedPhrases" => [%{"original" => "broad", "replacement" => "limited"}]
             },
             "stretchEdit" => %{
               "text" => "Modified clause text (stretch).",
               "rationale" => "Adds mutual obligation.",
               "confidence" => 65,
               "changedPhrases" => []
             },
             "negotiationPoints" => ["Limit scope", "Add mutual obligation"],
             "fallbackPosition" => "Accept with cap on liability."
           }),
         usage: %{input_tokens: 300, output_tokens: 200}
       }}
    end)

    assert {:ok, updated} = NegotiationAgent.run(state)
    assert length(updated.clauses) == 3

    # High-risk clauses should have edits
    c0 = Enum.find(updated.clauses, &(&1.index == 0))
    assert c0.safe_edit_text == "Modified clause text (safe)."
    assert c0.safe_edit_confidence == 90
    assert c0.stretch_edit_text == "Modified clause text (stretch)."
    assert c0.edit_strategy == "surgical"

    # Medium-risk clause should NOT have edits
    c1 = Enum.find(updated.clauses, &(&1.index == 1))
    refute Map.has_key?(c1, :safe_edit_text)

    # Escalation and themes populated
    assert updated.analysis.escalation_level in ["standard", "elevated", "critical"]
    assert length(updated.analysis.main_themes) > 0
    assert updated.system.current_agent == :negotiation
  end

  test "run/1 uses fallback on LLM error", %{state: state} do
    Mock.set_response({:error, :timeout})

    assert {:ok, updated} = NegotiationAgent.run(state)

    c0 = Enum.find(updated.clauses, &(&1.index == 0))
    assert c0.edit_strategy == "manual_review"
    assert c0.priority == "must_negotiate"
  end

  test "determine_priority/1 maps scores correctly" do
    assert NegotiationAgent.determine_priority(90) == "must_negotiate"
    assert NegotiationAgent.determine_priority(80) == "must_negotiate"
    assert NegotiationAgent.determine_priority(65) == "should_negotiate"
    assert NegotiationAgent.determine_priority(45) == "acceptable_with_conditions"
    assert NegotiationAgent.determine_priority(20) == "acceptable"
  end

  test "determine_escalation/1 identifies critical level" do
    clauses = [
      %{priority: "must_negotiate"},
      %{priority: "must_negotiate"},
      %{priority: "must_negotiate"}
    ]

    assert NegotiationAgent.determine_escalation(clauses) == "critical"
  end

  test "determine_escalation/1 identifies elevated level" do
    clauses = [%{priority: "must_negotiate"}, %{priority: "should_negotiate"}]
    assert NegotiationAgent.determine_escalation(clauses) == "elevated"
  end

  test "build_main_themes/1 returns top clause types by frequency" do
    clauses = [
      %{clause_type: "indemnity"},
      %{clause_type: "indemnity"},
      %{clause_type: "payment"},
      %{clause_type: "termination"}
    ]

    themes = NegotiationAgent.build_main_themes(clauses)
    assert hd(themes) == "indemnity"
    assert length(themes) == 3
  end
end
