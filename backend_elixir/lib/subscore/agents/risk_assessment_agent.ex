defmodule Subscore.Agents.RiskAssessmentAgent do
  @moduledoc """
  Phase 3 of the analysis pipeline: score each clause for risk 0-100.

  Strategy:
  - Parallel LLM calls with Task.async_stream (max_concurrency: 3)
  - Each clause scored from subcontractor perspective
  - Risk levels: 0-39=low, 40-69=medium, 70-100=high
  - Calculate overall_risk_score as weighted average
  """

  alias Subscore.Kernel.LLM.Gateway
  alias Subscore.Kernel.LLM.PromptRegistry

  # Process clauses sequentially through the Gateway GenServer to avoid
  # queuing calls that outlive Task.async_stream timeouts
  @max_concurrency 1

  @doc """
  Run risk assessment on all classified clauses.
  Returns `{:ok, updated_state}` or `{:error, reason, state}`.
  """
  def run(state) do
    assessed_clauses =
      state.clauses
      |> Task.async_stream(&assess_clause(&1, state.context.organization_id),
        max_concurrency: @max_concurrency,
        timeout: :timer.minutes(2)
      )
      |> Enum.map(fn
        {:ok, clause} -> clause
        {:exit, _reason} -> nil
      end)
      |> Enum.reject(&is_nil/1)
      |> Enum.sort_by(& &1.index)

    overall_score = calculate_overall_score(assessed_clauses)
    overall_level = score_to_level(overall_score)

    updated_state =
      state
      |> Map.put(:clauses, assessed_clauses)
      |> put_in([:analysis, :overall_risk_score], overall_score)
      |> put_in([:analysis, :overall_risk_level], overall_level)
      |> put_in([:system, :current_agent], :risk_assessment)

    {:ok, updated_state}
  end

  defp assess_clause(clause, org_id) do
    {:ok, %{system: system_prompt}} = PromptRegistry.get(:risk_assessment)
    {:ok, %{user: user_template}} = PromptRegistry.get(:risk_assessment)

    user_prompt =
      PromptRegistry.render(user_template, %{
        clause_type: clause[:clause_type] || "unknown",
        clause_text: clause.text
      })

    task_context = %{
      type: :risk_assessment,
      complexity: risk_complexity(clause),
      organization_id: org_id
    }

    prompt_opts = %{system_prompt: system_prompt, user_prompt: user_prompt}

    case Gateway.complete(task_context, prompt_opts, cache: false) do
      {:ok, %{content: content}} ->
        merge_risk(clause, content)

      {:error, _reason} ->
        fallback_risk(clause)
    end
  end

  defp merge_risk(clause, content) do
    case parse_json(content) do
      {:ok, result} ->
        score = result["riskScore"] || 50
        level = result["riskLevel"] || score_to_level(score)

        # C3: LLM-only backend — no rules engine here. adjusted_* intentionally mirror
        # the LLM score (no adjustment applied). The TS backend is canonical for
        # rules-adjusted scoring (clamp(llm + ruleAdjustment)); here adjusted == llm by
        # design, and rule_hits stays []. Do not read a divergent "adjusted" meaning
        # into these on this backend.
        Map.merge(clause, %{
          llm_risk_score: score,
          llm_risk_level: level,
          llm_explanation: result["explanation"] || "",
          adjusted_risk_score: score,
          adjusted_risk_level: level
        })

      {:error, _} ->
        fallback_risk(clause)
    end
  end

  defp fallback_risk(clause) do
    {score, level} = estimate_risk(clause[:clause_type])

    Map.merge(clause, %{
      llm_risk_score: score,
      llm_risk_level: level,
      llm_explanation: "Risk estimated via fallback rules (LLM unavailable).",
      adjusted_risk_score: score,
      adjusted_risk_level: level
    })
  end

  @doc "Calculate weighted average risk score across clauses."
  def calculate_overall_score([]), do: 0

  def calculate_overall_score(clauses) do
    {weighted_sum, total_weight} =
      Enum.reduce(clauses, {0, 0}, fn clause, {sum, weight} ->
        score = clause[:llm_risk_score] || clause[:adjusted_risk_score] || 50
        w = risk_weight(score)
        {sum + score * w, weight + w}
      end)

    if total_weight > 0, do: round(weighted_sum / total_weight), else: 0
  end

  defp risk_weight(score) when score >= 70, do: 2.0
  defp risk_weight(score) when score >= 40, do: 1.0
  defp risk_weight(_score), do: 0.5

  @doc "Convert numeric score to risk level string."
  def score_to_level(score) when score >= 70, do: "high"
  def score_to_level(score) when score >= 40, do: "medium"
  def score_to_level(_score), do: "low"

  defp risk_complexity(%{clause_type: type})
       when type in ["indemnity", "liquidated_damages", "insurance"],
       do: :high

  defp risk_complexity(_), do: :medium

  defp estimate_risk("indemnity"), do: {75, "high"}
  defp estimate_risk("liquidated_damages"), do: {70, "high"}
  defp estimate_risk("payment"), do: {55, "medium"}
  defp estimate_risk("termination"), do: {50, "medium"}
  defp estimate_risk("insurance"), do: {45, "medium"}
  defp estimate_risk("warranty"), do: {40, "medium"}
  defp estimate_risk(_), do: {30, "low"}

  defp parse_json(content) do
    cleaned =
      content
      |> String.replace(~r/```json\s*/, "")
      |> String.replace(~r/```\s*/, "")
      |> String.trim()

    case Jason.decode(cleaned) do
      {:ok, map} when is_map(map) -> {:ok, map}
      _ -> {:error, :invalid_json}
    end
  end
end
