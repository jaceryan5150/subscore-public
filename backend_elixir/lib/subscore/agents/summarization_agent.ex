defmodule Subscore.Agents.SummarizationAgent do
  @moduledoc """
  Phase 5 of the analysis pipeline: generate executive summary.

  Aggregates all analysis results and sends to LLM for a decision-maker summary.
  Template-based fallback when LLM unavailable.
  """

  alias Subscore.Kernel.LLM.Gateway
  alias Subscore.Kernel.LLM.PromptRegistry

  @doc """
  Run summarization on completed analysis state.
  Returns `{:ok, updated_state}`.
  """
  def run(state) do
    stats = compute_stats(state.clauses)

    {:ok, %{system: system_prompt}} = PromptRegistry.get(:summarization)
    {:ok, %{user: user_template}} = PromptRegistry.get(:summarization)

    critical_text = format_critical_clauses(state.clauses)

    user_prompt =
      PromptRegistry.render(user_template, %{
        contract_title: state.contract.title || "Untitled Contract",
        overall_risk_score: state.analysis.overall_risk_score || 0,
        high_risk_count: stats.high_count,
        medium_risk_count: stats.medium_count,
        low_risk_count: stats.low_count,
        must_negotiate_count: stats.must_negotiate,
        should_negotiate_count: stats.should_negotiate,
        critical_clauses: critical_text,
        main_themes: Enum.join(state.analysis.main_themes || [], ", ")
      })

    task_context = %{type: :summarization, organization_id: state.context.organization_id}
    prompt_opts = %{system_prompt: system_prompt, user_prompt: user_prompt}

    result =
      try do
        case Gateway.complete(task_context, prompt_opts, cache: false) do
          {:ok, %{content: content}} -> parse_summary(content)
          {:error, _reason} -> {:error, :llm_unavailable}
        end
      catch
        :exit, _ -> {:error, :gateway_timeout}
      end

    {summary_text, escalation} =
      case result do
        {:ok, parsed} ->
          {parsed["summaryText"], parsed["escalationLevel"] || state.analysis.escalation_level}

        {:error, _} ->
          {fallback_summary(state, stats), state.analysis.escalation_level}
      end

    updated_state =
      state
      |> put_in([:analysis, :summary_text], summary_text)
      |> put_in([:analysis, :escalation_level], escalation)
      |> put_in([:system, :current_agent], :summarization)

    {:ok, updated_state}
  end

  @doc "Compute clause statistics for the summary prompt."
  def compute_stats(clauses) do
    %{
      high_count: Enum.count(clauses, &(&1[:adjusted_risk_level] == "high")),
      medium_count: Enum.count(clauses, &(&1[:adjusted_risk_level] == "medium")),
      low_count: Enum.count(clauses, &(&1[:adjusted_risk_level] == "low")),
      must_negotiate: Enum.count(clauses, &(&1[:priority] == "must_negotiate")),
      should_negotiate: Enum.count(clauses, &(&1[:priority] == "should_negotiate")),
      total: length(clauses)
    }
  end

  defp format_critical_clauses(clauses) do
    clauses
    |> Enum.filter(&(&1[:adjusted_risk_level] == "high"))
    |> Enum.sort_by(&(-(&1[:adjusted_risk_score] || 0)))
    |> Enum.take(5)
    |> Enum.map(fn c ->
      "[#{c[:clause_type]}] (score: #{c[:adjusted_risk_score]}) #{String.slice(c.text, 0, 150)}..."
    end)
    |> Enum.join("\n")
  end

  defp parse_summary(content) do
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

  defp fallback_summary(state, stats) do
    score = state.analysis.overall_risk_score || 0
    level = state.analysis.overall_risk_level || "unknown"
    themes = Enum.join(state.analysis.main_themes || [], ", ")

    """
    CONTRACT RISK SUMMARY: #{state.contract.title || "Untitled"}

    Overall Risk: #{score}/100 (#{level})

    This contract contains #{stats.total} analyzed clauses: \
    #{stats.high_count} high-risk, #{stats.medium_count} medium-risk, \
    and #{stats.low_count} low-risk.

    #{if stats.must_negotiate > 0, do: "#{stats.must_negotiate} clause(s) require mandatory negotiation. ", else: ""}\
    #{if stats.should_negotiate > 0, do: "#{stats.should_negotiate} clause(s) should be negotiated. ", else: ""}

    Key risk areas: #{if themes != "", do: themes, else: "None identified"}.

    Recommendation: #{recommendation(score)}
    """
    |> String.trim()
  end

  defp recommendation(score) when score >= 70,
    do: "Do not sign without negotiation. Legal counsel review strongly recommended."

  defp recommendation(score) when score >= 40,
    do: "Negotiate key terms before signing. Review flagged clauses carefully."

  defp recommendation(_),
    do: "Contract terms are generally acceptable. Proceed with standard review."
end
