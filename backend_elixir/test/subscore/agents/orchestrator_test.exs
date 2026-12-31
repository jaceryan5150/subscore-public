defmodule Subscore.Agents.OrchestratorTest do
  use Subscore.DataCase, async: false

  alias Subscore.Accounts
  alias Subscore.Contracts
  alias Subscore.Kernel.LLM.Providers.Mock
  alias Subscore.Storage.Local

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)

    # Create org, user, upload fixture PDF, create contract + analysis
    {:ok, org} = Accounts.create_organization(%{name: "Orchestrator Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "orch-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    # Upload the test fixture PDF
    fixture_path = Path.join([File.cwd!(), "test", "fixtures", "sample_contract.pdf"])
    pdf_content = File.read!(fixture_path)
    {:ok, file_key} = Local.upload(org.id, "contract.pdf", pdf_content)

    # Create contract pointing to uploaded file
    {:ok, contract} =
      Contracts.create_contract(%{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        title: "Orchestrator Test Contract",
        source_file_url: file_key,
        file_type: "application/pdf",
        file_size_bytes: byte_size(pdf_content)
      })

    # Create analysis record
    {:ok, analysis} =
      Contracts.create_analysis(%{
        contract_id: contract.id,
        status: "not_started"
      })

    # Set up a versatile mock that responds appropriately to different phases.
    # Order matters: check most specific patterns first.
    Mock.set_response(fn opts ->
      cond do
        # Clause typing — system prompt mentions "classification"
        String.contains?(opts.system_prompt, "classification") ||
            String.contains?(opts.system_prompt, "classify") ->
          {:ok,
           %{
             content:
               Jason.encode!([
                 %{"index" => 0, "clauseType" => "indemnity", "subType" => "broad_form"},
                 %{"index" => 1, "clauseType" => "payment", "subType" => "net_30"}
               ]),
             usage: %{input_tokens: 100, output_tokens: 50}
           }}

        # Summarization — system prompt mentions "executive summary"
        String.contains?(opts.system_prompt, "executive summary") ->
          {:ok,
           %{
             content:
               Jason.encode!(%{
                 "summaryText" => "This contract presents moderate risk.",
                 "keyFindings" => ["Standard terms"],
                 "recommendations" => ["Review flagged clauses"],
                 "escalationLevel" => "standard"
               }),
             usage: %{input_tokens: 100, output_tokens: 50}
           }}

        # Negotiation — system prompt mentions "SURGICAL" or "negotiat"
        String.contains?(opts.system_prompt, "SURGICAL") ||
            String.contains?(opts.system_prompt, "negotiat") ->
          {:ok,
           %{
             content:
               Jason.encode!(%{
                 "priority" => "should_negotiate",
                 "safeEdit" => %{
                   "text" => "Modified clause.",
                   "rationale" => "Adds limitation.",
                   "confidence" => 80
                 },
                 "stretchEdit" => %{
                   "text" => "Aggressive revision.",
                   "rationale" => "Mutual obligation.",
                   "confidence" => 55
                 },
                 "negotiationPoints" => ["Limit scope"],
                 "fallbackPosition" => "Accept with cap."
               }),
             usage: %{input_tokens: 100, output_tokens: 50}
           }}

        # Risk assessment — default catch-all (risk scoring)
        true ->
          {:ok,
           %{
             content:
               Jason.encode!(%{
                 "riskScore" => 65,
                 "riskLevel" => "medium",
                 "explanation" => "Moderate risk identified."
               }),
             usage: %{input_tokens: 100, output_tokens: 50}
           }}
      end
    end)

    on_exit(fn ->
      # Clean up uploaded file
      Local.delete(file_key)
    end)

    {:ok, org: org, user: user, contract: contract, analysis: analysis}
  end

  test "full pipeline runs to completion", %{
    org: org,
    user: user,
    contract: contract,
    analysis: analysis
  } do
    # Start orchestrator
    {:ok, pid} =
      Subscore.Contracts.PipelineSupervisor.start_analysis(
        analysis.id,
        contract.id,
        org.id,
        user.id
      )

    # Wait for orchestrator to complete (it stops :normal when done)
    ref = Process.monitor(pid)

    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 30_000

    # Verify analysis was updated
    updated_analysis = Contracts.get_analysis!(analysis.id)
    assert updated_analysis.status == "completed"
    assert updated_analysis.overall_risk_score != nil
    assert updated_analysis.overall_risk_level != nil
    assert updated_analysis.summary_text != nil
    assert updated_analysis.completed_at != nil

    # Verify clauses were persisted
    clauses = Contracts.list_clauses(analysis.id)
    assert length(clauses) > 0

    # At least some clauses should have types
    typed = Enum.filter(clauses, &(&1.clause_type != nil))
    assert length(typed) > 0

    # Verify checkpoints were saved (one per phase)
    checkpoint = Contracts.get_latest_checkpoint(analysis.id)
    assert checkpoint != nil
    # All 5 phases should have checkpoints
    assert Contracts.count_checkpoints(analysis.id) == 5
  end

  test "pipeline marks analysis as failed on error", %{
    org: org,
    user: user
  } do
    # Create a contract with a non-existent file to make parsing fail
    {:ok, bad_contract} =
      Contracts.create_contract(%{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        title: "Bad Contract",
        source_file_url: "nonexistent/file.pdf",
        file_type: "application/pdf",
        file_size_bytes: 100
      })

    {:ok, bad_analysis} =
      Contracts.create_analysis(%{
        contract_id: bad_contract.id,
        status: "not_started"
      })

    {:ok, pid} =
      Subscore.Contracts.PipelineSupervisor.start_analysis(
        bad_analysis.id,
        bad_contract.id,
        org.id,
        user.id
      )

    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, ^pid, :normal}, 10_000

    # Verify analysis was marked as failed
    failed_analysis = Contracts.get_analysis!(bad_analysis.id)
    assert failed_analysis.status == "failed"
  end

  test "supervisor is running" do
    assert Process.whereis(Subscore.Contracts.PipelineSupervisor) |> is_pid()
  end
end
