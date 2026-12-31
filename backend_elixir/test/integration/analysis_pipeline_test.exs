defmodule Subscore.Integration.AnalysisPipelineTest do
  @moduledoc """
  Full end-to-end integration test:
  1. Signup
  2. Upload PDF → creates contract
  3. POST analyze → starts pipeline
  4. Wait for analysis to complete
  5. Verify: clauses have types + risk scores, analysis has summary, checkpoints exist
  """
  use SubscoreWeb.ConnCase, async: false

  alias Subscore.Contracts
  alias Subscore.Kernel.LLM.Providers.Mock
  alias Subscore.Storage.Local

  @timeout 30_000

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)

    # Phase-aware mock — identifies request type from system prompt
    Mock.set_response(fn opts ->
      cond do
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

        String.contains?(opts.system_prompt, "executive summary") ->
          {:ok,
           %{
             content:
               Jason.encode!(%{
                 "summaryText" => "Moderate risk contract requiring negotiation.",
                 "keyFindings" => ["Broad indemnity", "Standard payment"],
                 "recommendations" => ["Negotiate indemnity clause"],
                 "escalationLevel" => "elevated"
               }),
             usage: %{input_tokens: 100, output_tokens: 50}
           }}

        String.contains?(opts.system_prompt, "SURGICAL") ->
          {:ok,
           %{
             content:
               Jason.encode!(%{
                 "priority" => "must_negotiate",
                 "safeEdit" => %{
                   "text" =>
                     "Contractor shall indemnify Owner from claims arising from Contractor's negligence.",
                   "rationale" => "Limits scope to Contractor's own negligence.",
                   "confidence" => 88
                 },
                 "stretchEdit" => %{
                   "text" => "Mutual indemnification limited to each party's negligence.",
                   "rationale" => "Creates mutual obligation.",
                   "confidence" => 62
                 },
                 "negotiationPoints" => ["Limit indemnity scope", "Add mutual obligation"],
                 "fallbackPosition" => "Accept with mutual cap on liability."
               }),
             usage: %{input_tokens: 100, output_tokens: 50}
           }}

        true ->
          {:ok,
           %{
             content:
               Jason.encode!(%{
                 "riskScore" => 78,
                 "riskLevel" => "high",
                 "explanation" =>
                   "Broad form indemnity transfers significant liability to subcontractor."
               }),
             usage: %{input_tokens: 100, output_tokens: 50}
           }}
      end
    end)

    :ok
  end

  test "full pipeline: signup → upload → analyze → verify" do
    # Step 1: Create org and user (Supabase handles signup in production)
    {:ok, org} =
      Subscore.Accounts.create_organization(%{
        name: "Integration Test LLC #{System.unique_integer([:positive])}"
      })

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "int-test-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id,
        role: "admin"
      })

    {:ok, token, _claims} = Subscore.AuthHelper.encode_and_sign(user)

    auth_conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    # Step 2: Upload PDF
    fixture_path = Path.join([File.cwd!(), "test", "fixtures", "sample_contract.pdf"])

    upload = %Plug.Upload{
      path: fixture_path,
      filename: "test_integration_contract.pdf",
      content_type: "application/pdf"
    }

    upload_response =
      auth_conn
      |> post(~p"/api/contracts/upload", %{"file" => upload})
      |> json_response(201)

    contract_id = upload_response["contract"]["id"]
    assert contract_id != nil
    file_key = upload_response["contract"]["sourceFileUrl"]

    on_exit(fn -> Local.delete(file_key) end)

    # Step 3: Start analysis
    analyze_response =
      auth_conn
      |> post(~p"/api/contracts/#{contract_id}/analyze")
      |> json_response(202)

    analysis_id = analyze_response["analysisId"]
    assert analysis_id != nil

    # Step 4: Wait for analysis to complete (poll)
    analysis = poll_until_complete(analysis_id, auth_conn)
    assert analysis["status"] == "completed"

    # Step 5: Verify results
    assert analysis["overallRiskScore"] != nil
    assert analysis["overallRiskLevel"] != nil
    assert analysis["summaryText"] =~ "Moderate risk"

    # Verify clauses were created and scored
    clauses_response =
      auth_conn
      |> get(~p"/api/analyses/#{analysis_id}/clauses")
      |> json_response(200)

    assert clauses_response["total"] > 0
    clauses = clauses_response["clauses"]

    # All clauses should have types (from clause typing agent)
    typed_count = Enum.count(clauses, &(&1["clauseType"] != nil))
    assert typed_count > 0

    # All clauses should have risk scores
    scored_count = Enum.count(clauses, &(&1["adjustedRiskScore"] != nil))
    assert scored_count > 0

    # High-risk clauses should have negotiation edits
    high_risk = Enum.filter(clauses, &(&1["adjustedRiskLevel"] == "high"))

    if length(high_risk) > 0 do
      first_high = hd(high_risk)
      assert first_high["safeEditText"] != nil
    end

    # Verify checkpoints were saved
    checkpoint = Contracts.get_latest_checkpoint(analysis_id)
    assert checkpoint != nil

    checkpoint_count = Contracts.count_checkpoints(analysis_id)
    assert checkpoint_count == 5
  end

  # Poll GET /api/analyses/:id until status is completed or failed.
  defp poll_until_complete(analysis_id, conn, deadline \\ nil) do
    deadline = deadline || System.monotonic_time(:millisecond) + @timeout

    response =
      conn
      |> get(~p"/api/analyses/#{analysis_id}")
      |> json_response(200)

    status = response["analysis"]["status"]

    if status in ["completed", "failed"] do
      response["analysis"]
    else
      now = System.monotonic_time(:millisecond)

      if now >= deadline do
        flunk("Timed out waiting for analysis #{analysis_id} to complete. Status: #{status}")
      else
        Process.sleep(500)
        poll_until_complete(analysis_id, conn, deadline)
      end
    end
  end
end
