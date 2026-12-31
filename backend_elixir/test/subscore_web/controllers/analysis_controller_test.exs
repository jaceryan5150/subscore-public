defmodule SubscoreWeb.AnalysisControllerTest do
  use SubscoreWeb.ConnCase, async: false

  alias Subscore.Accounts
  alias Subscore.Contracts
  alias Subscore.Kernel.LLM.Providers.Mock

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)

    # Terminate any orchestrators spawned during this test before the sandbox closes.
    # This prevents Ecto.StaleEntryError when the sandbox transaction is rolled back
    # while an orphaned orchestrator is still trying to make DB calls.
    on_exit(fn ->
      Subscore.Contracts.PipelineSupervisor
      |> DynamicSupervisor.which_children()
      |> Enum.each(fn {_, pid, _, _} ->
        if is_pid(pid) do
          ref = Process.monitor(pid)
          DynamicSupervisor.terminate_child(Subscore.Contracts.PipelineSupervisor, pid)

          receive do
            {:DOWN, ^ref, :process, ^pid, _} -> :ok
          after
            200 -> :ok
          end
        end
      end)
    end)

    {:ok, org} = Accounts.create_organization(%{name: "Analysis API Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "analysis-api-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    {:ok, contract} =
      Contracts.create_contract(%{
        organization_id: org.id,
        uploaded_by_user_id: user.id,
        title: "Test Contract",
        source_file_url: "nonexistent/file.pdf",
        file_type: "application/pdf",
        file_size_bytes: 1024
      })

    {:ok, conn: conn, org: org, user: user, contract: contract}
  end

  describe "POST /api/contracts/:contract_id/analyze" do
    test "starts analysis and returns 202 accepted", %{conn: conn, contract: contract} do
      conn = post(conn, ~p"/api/contracts/#{contract.id}/analyze")
      response = json_response(conn, 202)

      assert response["analysisId"] != nil
      assert response["status"] == "in_progress"
    end

    test "returns 404 for contract not in org", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = post(conn, ~p"/api/contracts/#{fake_id}/analyze")
      assert json_response(conn, 404)["error"] == "Contract not found"
    end
  end

  describe "GET /api/contracts/:contract_id/analyses" do
    test "returns empty list when no analyses", %{conn: conn, contract: contract} do
      conn = get(conn, ~p"/api/contracts/#{contract.id}/analyses")
      response = json_response(conn, 200)
      assert response["analyses"] == []
    end

    test "returns analyses for contract", %{conn: conn, contract: contract} do
      {:ok, _analysis} =
        Contracts.create_analysis(%{
          contract_id: contract.id,
          status: "completed",
          overall_risk_score: 65,
          overall_risk_level: "medium"
        })

      conn = get(conn, ~p"/api/contracts/#{contract.id}/analyses")
      response = json_response(conn, 200)

      assert length(response["analyses"]) == 1
      assert hd(response["analyses"])["status"] == "completed"
    end
  end

  describe "GET /api/analyses/:id" do
    test "returns analysis by id", %{conn: conn, contract: contract} do
      {:ok, analysis} =
        Contracts.create_analysis(%{
          contract_id: contract.id,
          status: "completed",
          overall_risk_score: 72,
          overall_risk_level: "high"
        })

      conn = get(conn, ~p"/api/analyses/#{analysis.id}")
      response = json_response(conn, 200)

      assert response["analysis"]["id"] == analysis.id
      assert response["analysis"]["status"] == "completed"
      assert response["analysis"]["overallRiskScore"] == 72
    end

    test "returns 404 for missing analysis", %{conn: conn} do
      fake_id = Ecto.UUID.generate()
      conn = get(conn, ~p"/api/analyses/#{fake_id}")
      assert json_response(conn, 404)
    end
  end

  describe "GET /api/analyses/:analysis_id/clauses" do
    setup %{contract: contract} do
      {:ok, analysis} =
        Contracts.create_analysis(%{
          contract_id: contract.id,
          status: "completed"
        })

      # Insert a couple of clauses directly
      Contracts.create_clauses_batch(analysis.id, [
        %{index: 0, text: "Indemnity clause text here.", heading: "ARTICLE 1"},
        %{index: 1, text: "Payment within 30 days.", heading: "ARTICLE 2"}
      ])

      # Set risk levels on clauses
      Contracts.update_clauses_batch(analysis.id, [
        %{index: 0, adjusted_risk_level: "high", adjusted_risk_score: 80},
        %{index: 1, adjusted_risk_level: "medium", adjusted_risk_score: 45}
      ])

      {:ok, analysis: analysis}
    end

    test "returns all clauses", %{conn: conn, analysis: analysis} do
      conn = get(conn, ~p"/api/analyses/#{analysis.id}/clauses")
      response = json_response(conn, 200)

      assert response["total"] == 2
      assert length(response["clauses"]) == 2
    end

    test "filters clauses by riskLevel", %{conn: conn, analysis: analysis} do
      conn = get(conn, ~p"/api/analyses/#{analysis.id}/clauses?riskLevel=high")
      response = json_response(conn, 200)

      assert response["total"] == 1
      assert hd(response["clauses"])["adjustedRiskLevel"] == "high"
    end
  end
end
