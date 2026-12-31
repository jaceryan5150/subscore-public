defmodule Subscore.Agents.ParsingAgentTest do
  use ExUnit.Case, async: true

  alias Subscore.Agents.ParsingAgent
  alias Subscore.Storage.Local

  @org_id "parse-test-#{:erlang.unique_integer([:positive])}"

  setup do
    # Upload the sample PDF to local storage
    pdf_content = File.read!(Path.join([__DIR__, "../../fixtures/sample_contract.pdf"]))
    {:ok, file_key} = Local.upload(@org_id, "test_contract.pdf", pdf_content)

    state = %{
      context: %{
        analysis_id: "test-analysis",
        contract_id: "test-contract",
        organization_id: @org_id,
        user_id: "test-user"
      },
      contract: %{
        id: "test-contract",
        title: "Test Contract",
        source_file_url: file_key,
        raw_text: ""
      },
      clauses: [],
      analysis: %{
        overall_risk_score: nil,
        summary_text: nil,
        main_themes: [],
        escalation_level: nil
      },
      system: %{current_agent: :init, errors: []}
    }

    on_exit(fn -> Local.delete(file_key) end)

    {:ok, state: state, file_key: file_key}
  end

  test "run/1 extracts text and populates clauses", %{state: state} do
    assert {:ok, updated} = ParsingAgent.run(state)

    # Raw text should be populated
    assert String.length(updated.contract.raw_text) > 0

    assert String.contains?(updated.contract.raw_text, "INDEMNIFICATION") or
             String.contains?(updated.contract.raw_text, "indemnif")

    # Clauses should be populated
    assert length(updated.clauses) > 0

    # Each clause should have index, text, heading
    first = hd(updated.clauses)
    assert is_integer(first.index)
    assert is_binary(first.text)

    # System state should be updated
    assert updated.system.current_agent == :parsing
  end

  test "run/1 returns error for missing file" do
    state = %{
      contract: %{source_file_url: "nonexistent/file.pdf"},
      clauses: [],
      system: %{current_agent: :init, errors: []}
    }

    assert {:error, :enoent, updated} = ParsingAgent.run(state)
    assert :enoent in updated.system.errors
  end
end
