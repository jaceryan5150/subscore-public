defmodule Subscore.Agents.NegotiationAgent do
  @moduledoc """
  Phase 4 of the analysis pipeline: generate surgical edits for high-risk clauses.

  Strategy:
  - Filter to clauses with adjusted_risk_level == "high" or score >= 70
  - For each: generate safe_edit and stretch_edit via LLM
  - Determine priority: must_negotiate, should_negotiate, acceptable_with_conditions, acceptable
  - Calculate escalation_level from priority distribution
  - Build main_themes from critical clause types
  """

  alias Subscore.Kernel.LLM.Gateway
  alias Subscore.Kernel.LLM.PromptRegistry

  @doc """
  Run negotiation recommendations on high-risk clauses.
  Returns `{:ok, updated_state}`.
  """
  def run(state) do
    {high_risk, others} = partition_by_risk(state.clauses)

    negotiated =
      Enum.map(high_risk, fn clause ->
        try do
          negotiate_clause(clause, state.context.organization_id)
        catch
          :exit, reason ->
            require Logger

            Logger.error("NegotiationAgent clause #{clause[:index]} exited: #{inspect(reason)}")

            fallback_negotiation(clause)
        end
      end)

    all_clauses =
      (negotiated ++ others)
      |> Enum.sort_by(& &1.index)

    escalation = determine_escalation(negotiated)
    themes = build_main_themes(negotiated)

    updated_state =
      state
      |> Map.put(:clauses, all_clauses)
      |> put_in([:analysis, :escalation_level], escalation)
      |> put_in([:analysis, :main_themes], themes)
      |> put_in([:system, :current_agent], :negotiation)

    {:ok, updated_state}
  end

  defp partition_by_risk(clauses) do
    Enum.split_with(clauses, fn c ->
      c[:adjusted_risk_level] == "high" or (c[:adjusted_risk_score] || 0) >= 70
    end)
  end

  defp negotiate_clause(clause, org_id) do
    {:ok, %{system: system_prompt, user: user_template}} = PromptRegistry.get(:negotiation)

    user_prompt =
      PromptRegistry.render(user_template, %{
        clause_type: clause[:clause_type] || "unknown",
        risk_score: clause[:adjusted_risk_score] || clause[:llm_risk_score] || 0,
        clause_text: clause.text,
        risk_explanation: clause[:llm_explanation] || ""
      })

    task_context = %{
      type: :negotiation,
      complexity: negotiation_complexity(clause),
      organization_id: org_id
    }

    prompt_opts = %{system_prompt: system_prompt, user_prompt: user_prompt}

    case Gateway.complete(task_context, prompt_opts, cache: false) do
      {:ok, %{content: content}} ->
        merge_negotiation(clause, content)

      {:error, _reason} ->
        fallback_negotiation(clause)
    end
  end

  defp merge_negotiation(clause, content) do
    case parse_json(content) do
      {:ok, result} ->
        priority = result["priority"] || determine_priority(clause[:adjusted_risk_score] || 0)
        safe = result["safeEdit"] || %{}
        stretch = result["stretchEdit"] || %{}

        Map.merge(clause, %{
          safe_edit_text: safe["text"],
          safe_edit_rationale: safe["rationale"],
          safe_edit_confidence: safe["confidence"],
          stretch_edit_text: stretch["text"],
          stretch_edit_rationale: stretch["rationale"],
          stretch_edit_confidence: stretch["confidence"],
          edit_strategy: "surgical",
          negotiation_points: Jason.encode!(result["negotiationPoints"] || []),
          changed_phrases: extract_changed_phrases(safe, stretch),
          priority: priority
        })

      {:error, _} ->
        fallback_negotiation(clause)
    end
  end

  defp fallback_negotiation(clause) do
    priority = determine_priority(clause[:adjusted_risk_score] || 0)

    Map.merge(clause, %{
      safe_edit_text: nil,
      safe_edit_rationale: "LLM unavailable — manual review recommended.",
      safe_edit_confidence: nil,
      stretch_edit_text: nil,
      stretch_edit_rationale: "LLM unavailable — manual review recommended.",
      stretch_edit_confidence: nil,
      edit_strategy: "manual_review",
      negotiation_points: "[]",
      priority: priority
    })
  end

  @doc "Determine priority from risk score."
  def determine_priority(score) when score >= 80, do: "must_negotiate"
  def determine_priority(score) when score >= 60, do: "should_negotiate"
  def determine_priority(score) when score >= 40, do: "acceptable_with_conditions"
  def determine_priority(_), do: "acceptable"

  @doc "Determine escalation level from priority distribution."
  def determine_escalation(negotiated_clauses) do
    priorities = Enum.map(negotiated_clauses, & &1[:priority])
    must_count = Enum.count(priorities, &(&1 == "must_negotiate"))
    should_count = Enum.count(priorities, &(&1 == "should_negotiate"))

    cond do
      must_count >= 3 -> "critical"
      must_count >= 1 -> "elevated"
      should_count >= 2 -> "elevated"
      true -> "standard"
    end
  end

  @doc "Build main themes from high-risk clause types."
  def build_main_themes(negotiated_clauses) do
    negotiated_clauses
    |> Enum.map(& &1[:clause_type])
    |> Enum.reject(&is_nil/1)
    |> Enum.frequencies()
    |> Enum.sort_by(fn {_type, count} -> -count end)
    |> Enum.map(fn {type, _count} -> type end)
    |> Enum.take(5)
  end

  defp negotiation_complexity(%{adjusted_risk_score: score}) when score >= 80, do: :high
  defp negotiation_complexity(_), do: :medium

  defp extract_changed_phrases(safe, stretch) do
    safe_phrases = (safe["changedPhrases"] || []) |> Enum.map(&format_phrase/1)
    stretch_phrases = (stretch["changedPhrases"] || []) |> Enum.map(&format_phrase/1)
    Enum.uniq(safe_phrases ++ stretch_phrases)
  end

  defp format_phrase(%{"original" => orig, "replacement" => repl}), do: "#{orig} → #{repl}"
  defp format_phrase(phrase) when is_binary(phrase), do: phrase
  defp format_phrase(_), do: ""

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
