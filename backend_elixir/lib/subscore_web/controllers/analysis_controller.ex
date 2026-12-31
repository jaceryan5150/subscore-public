defmodule SubscoreWeb.AnalysisController do
  use SubscoreWeb, :controller

  require Logger

  alias Subscore.Contracts
  alias Subscore.Contracts.PipelineSupervisor

  @doc """
  POST /api/contracts/:contract_id/analyze

  Starts async analysis pipeline. Returns 202 Accepted with analysis ID.
  """
  def create(conn, %{"contract_id" => contract_id}) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    with {:ok, contract} <- fetch_org_contract(contract_id, org_id),
         {:ok, analysis} <-
           Contracts.create_analysis(%{contract_id: contract.id, status: "not_started"}),
         {:ok, _pid} <-
           PipelineSupervisor.start_analysis(analysis.id, contract.id, org_id, user_id) do
      conn
      |> put_status(:accepted)
      |> json(%{analysisId: analysis.id, status: "in_progress"})
    else
      {:error, :not_found} ->
        conn |> put_status(:not_found) |> json(%{error: "Contract not found"})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn |> put_status(:unprocessable_entity) |> json(%{error: format_errors(changeset)})

      {:error, reason} ->
        Logger.error("Analysis creation failed: #{inspect(reason)}")
        conn |> put_status(:internal_server_error) |> json(%{error: "Failed to start analysis"})
    end
  end

  @doc """
  GET /api/contracts/:contract_id/analyses

  List all analyses for a contract. Enforces org ownership.
  """
  def index(conn, %{"contract_id" => contract_id}) do
    org_id = conn.assigns.organization_id

    with {:ok, contract} <- fetch_org_contract(contract_id, org_id) do
      analyses = Contracts.list_analyses(contract.id)
      json(conn, %{analyses: Enum.map(analyses, &analysis_json/1)})
    else
      {:error, :not_found} ->
        conn |> put_status(:not_found) |> json(%{error: "Contract not found"})
    end
  end

  @doc """
  GET /api/analyses/:id

  Returns analysis with full results. Enforces org ownership via contract.
  """
  def show(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Contracts.get_analysis_with_contract(id) do
      %{contract: %{organization_id: ^org_id}} = analysis ->
        json(conn, %{analysis: analysis_json(analysis)})

      nil ->
        conn |> put_status(:not_found) |> json(%{error: "Analysis not found"})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Analysis not found"})
    end
  end

  @doc """
  GET /api/analyses/:analysis_id/clauses

  Returns clauses for an analysis with optional ?riskLevel= filter.
  """
  def clauses(conn, %{"analysis_id" => analysis_id} = params) do
    org_id = conn.assigns.organization_id

    case Contracts.get_analysis_with_contract(analysis_id) do
      %{contract: %{organization_id: ^org_id}} ->
        risk_level = Map.get(params, "riskLevel")
        limit = Map.get(params, "limit", "100") |> String.to_integer()
        offset = Map.get(params, "offset", "0") |> String.to_integer()

        clauses = Contracts.list_clauses(analysis_id, limit: limit, offset: offset)

        filtered =
          if risk_level do
            Enum.filter(clauses, &(&1.adjusted_risk_level == risk_level))
          else
            clauses
          end

        json(conn, %{clauses: Enum.map(filtered, &clause_json/1), total: length(filtered)})

      nil ->
        conn |> put_status(:not_found) |> json(%{error: "Analysis not found"})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Analysis not found"})
    end
  end

  # --- Helpers ---

  defp fetch_org_contract(contract_id, org_id) do
    case Contracts.get_contract(contract_id) do
      %{organization_id: ^org_id} = contract -> {:ok, contract}
      %{} -> {:error, :not_found}
      nil -> {:error, :not_found}
    end
  end

  defp analysis_json(analysis) do
    %{
      id: analysis.id,
      contractId: analysis.contract_id,
      status: analysis.status,
      overallRiskScore: analysis.overall_risk_score,
      overallRiskLevel: analysis.overall_risk_level,
      escalationLevel: analysis.escalation_level,
      mainThemes: analysis.main_themes,
      summaryText: analysis.summary_text,
      negotiationNotes: analysis.negotiation_notes,
      llmModel: analysis.llm_model,
      promptVersion: analysis.prompt_version,
      rulesetVersion: analysis.ruleset_version,
      startedAt: analysis.started_at,
      completedAt: analysis.completed_at,
      createdAt: analysis.created_at,
      updatedAt: analysis.updated_at
    }
  end

  defp clause_json(clause) do
    %{
      id: clause.id,
      index: clause.index,
      heading: clause.heading,
      text: clause.text,
      clauseType: clause.clause_type,
      subType: clause.sub_type,
      pageStart: clause.page_start,
      pageEnd: clause.page_end,
      llmRiskScore: clause.llm_risk_score,
      llmRiskLevel: clause.llm_risk_level,
      llmExplanation: clause.llm_explanation,
      adjustedRiskScore: clause.adjusted_risk_score,
      adjustedRiskLevel: clause.adjusted_risk_level,
      safeEditText: clause.safe_edit_text,
      safeEditRationale: clause.safe_edit_rationale,
      safeEditConfidence: clause.safe_edit_confidence,
      stretchEditText: clause.stretch_edit_text,
      stretchEditRationale: clause.stretch_edit_rationale,
      stretchEditConfidence: clause.stretch_edit_confidence,
      editStrategy: clause.edit_strategy,
      negotiationTalkingPoints: clause.negotiation_points,
      tags: clause.tags || [],
      ruleHits: clause.rule_hits || []
    }
  end

  defp format_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
