defmodule Subscore.Agents.ClauseTypingAgentTest do
  use ExUnit.Case, async: false

  alias Subscore.Agents.ClauseTypingAgent
  alias Subscore.Kernel.LLM.Providers.Mock

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)

    clauses = [
      %{
        index: 0,
        heading: "INDEMNIFICATION",
        text: "The Contractor shall indemnify and hold harmless the Owner from all claims."
      },
      %{
        index: 1,
        heading: "PAYMENT",
        text: "Payment shall be made within 30 days of receipt of invoice. Retainage of 10%."
      },
      %{
        index: 2,
        heading: "TERMINATION",
        text: "Either party may terminate this Agreement for cause upon 30 days notice."
      }
    ]

    state = %{
      context: %{analysis_id: "a1", contract_id: "c1", organization_id: "org1", user_id: "u1"},
      contract: %{id: "c1", title: "Test", source_file_url: "", raw_text: ""},
      clauses: clauses,
      analysis: %{
        overall_risk_score: nil,
        summary_text: nil,
        main_themes: [],
        escalation_level: nil
      },
      system: %{current_agent: :parsing, errors: []}
    }

    {:ok, state: state}
  end

  test "run/1 classifies clauses via LLM when response is valid JSON", %{state: state} do
    Mock.set_response(fn _opts ->
      {:ok,
       %{
         content:
           Jason.encode!([
             %{
               "index" => 0,
               "clauseType" => "indemnity",
               "subType" => "broad_form",
               "confidence" => 0.95
             },
             %{
               "index" => 1,
               "clauseType" => "payment",
               "subType" => "retainage",
               "confidence" => 0.9
             },
             %{
               "index" => 2,
               "clauseType" => "termination",
               "subType" => "for_cause",
               "confidence" => 0.88
             }
           ]),
         usage: %{input_tokens: 500, output_tokens: 100}
       }}
    end)

    assert {:ok, updated} = ClauseTypingAgent.run(state)
    assert length(updated.clauses) == 3

    [c0, c1, c2] = updated.clauses
    assert c0.clause_type == "indemnity"
    assert c0.sub_type == "broad_form"
    assert c1.clause_type == "payment"
    assert c2.clause_type == "termination"
    assert updated.system.current_agent == :clause_typing
  end

  test "run/1 falls back to keyword matching on LLM error", %{state: state} do
    Mock.set_response({:error, :timeout})

    assert {:ok, updated} = ClauseTypingAgent.run(state)
    assert length(updated.clauses) == 3

    [c0, c1, c2] = updated.clauses
    assert c0.clause_type == "indemnity"
    assert c1.clause_type == "payment"
    assert c2.clause_type == "termination"
  end

  test "fallback_classify/1 correctly matches known clause types" do
    assert %{clause_type: "indemnity"} =
             ClauseTypingAgent.fallback_classify(%{
               index: 0,
               text: "The contractor shall indemnify the owner"
             })

    assert %{clause_type: "insurance"} =
             ClauseTypingAgent.fallback_classify(%{
               index: 0,
               text: "Workers compensation insurance coverage required"
             })

    assert %{clause_type: "other"} =
             ClauseTypingAgent.fallback_classify(%{
               index: 0,
               text: "This is some generic clause text with no keywords"
             })
  end

  test "run/1 handles markdown-wrapped JSON from LLM", %{state: state} do
    Mock.set_response(fn _opts ->
      {:ok,
       %{
         content:
           "```json\n" <>
             Jason.encode!([
               %{"index" => 0, "clauseType" => "indemnity", "subType" => "mutual"},
               %{"index" => 1, "clauseType" => "payment", "subType" => "net_30"},
               %{"index" => 2, "clauseType" => "termination", "subType" => "convenience"}
             ]) <> "\n```",
         usage: %{input_tokens: 500, output_tokens: 100}
       }}
    end)

    assert {:ok, updated} = ClauseTypingAgent.run(state)
    assert hd(updated.clauses).clause_type == "indemnity"
  end
end
