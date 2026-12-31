defmodule Subscore.Agents.SummarizationAgentTest do
  use ExUnit.Case, async: false

  alias Subscore.Agents.SummarizationAgent
  alias Subscore.Kernel.LLM.Providers.Mock

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)

    clauses = [
      %{
        index: 0,
        clause_type: "indemnity",
        text: "Broad indemnity clause text here.",
        adjusted_risk_score: 85,
        adjusted_risk_level: "high",
        priority: "must_negotiate"
      },
      %{
        index: 1,
        clause_type: "payment",
        text: "Payment within 30 days.",
        adjusted_risk_score: 45,
        adjusted_risk_level: "medium",
        priority: nil
      },
      %{
        index: 2,
        clause_type: "scope_of_work",
        text: "Standard scope of work description.",
        adjusted_risk_score: 20,
        adjusted_risk_level: "low",
        priority: nil
      }
    ]

    state = %{
      context: %{analysis_id: "a1", contract_id: "c1", organization_id: "org1", user_id: "u1"},
      contract: %{
        id: "c1",
        title: "Test Construction Contract",
        source_file_url: "",
        raw_text: ""
      },
      clauses: clauses,
      analysis: %{
        overall_risk_score: 65,
        overall_risk_level: "medium",
        summary_text: nil,
        main_themes: ["indemnity", "payment"],
        escalation_level: "elevated"
      },
      system: %{current_agent: :negotiation, errors: []}
    }

    {:ok, state: state}
  end

  test "run/1 generates summary via LLM", %{state: state} do
    Mock.set_response(fn _opts ->
      {:ok,
       %{
         content:
           Jason.encode!(%{
             "summaryText" => "This contract presents moderate risk with key indemnity concerns.",
             "keyFindings" => ["Broad indemnity", "Standard payment terms"],
             "recommendations" => ["Negotiate indemnity clause", "Accept payment terms"],
             "escalationLevel" => "elevated"
           }),
         usage: %{input_tokens: 500, output_tokens: 200}
       }}
    end)

    assert {:ok, updated} = SummarizationAgent.run(state)

    assert updated.analysis.summary_text ==
             "This contract presents moderate risk with key indemnity concerns."

    assert updated.analysis.escalation_level == "elevated"
    assert updated.system.current_agent == :summarization
  end

  test "run/1 uses template fallback on LLM error", %{state: state} do
    Mock.set_response({:error, :timeout})

    assert {:ok, updated} = SummarizationAgent.run(state)
    assert String.contains?(updated.analysis.summary_text, "CONTRACT RISK SUMMARY")
    assert String.contains?(updated.analysis.summary_text, "65/100")
    assert String.contains?(updated.analysis.summary_text, "1 high-risk")
    assert String.contains?(updated.analysis.summary_text, "Negotiate key terms")
  end

  test "compute_stats/1 counts clause categories correctly" do
    clauses = [
      %{adjusted_risk_level: "high", priority: "must_negotiate"},
      %{adjusted_risk_level: "high", priority: "should_negotiate"},
      %{adjusted_risk_level: "medium", priority: nil},
      %{adjusted_risk_level: "low", priority: nil}
    ]

    stats = SummarizationAgent.compute_stats(clauses)
    assert stats.high_count == 2
    assert stats.medium_count == 1
    assert stats.low_count == 1
    assert stats.must_negotiate == 1
    assert stats.should_negotiate == 1
    assert stats.total == 4
  end
end
