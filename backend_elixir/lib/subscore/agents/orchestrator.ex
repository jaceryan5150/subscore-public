defmodule Subscore.Agents.Orchestrator do
  @moduledoc """
  GenServer that orchestrates the 5-phase contract analysis pipeline.

  Lifecycle:
  1. init/1 — receives analysis context, sends self() :run_pipeline
  2. handle_info(:run_pipeline) — runs all 5 phases sequentially
  3. Between phases: saves checkpoint, broadcasts progress
  4. On completion: persists results to DB, terminates
  5. On failure: marks analysis as failed, terminates

  Started as a temporary child under Contracts.PipelineSupervisor (DynamicSupervisor).
  """
  use GenServer, restart: :temporary

  require Logger

  alias Subscore.Contracts
  alias Subscore.Kernel.EventBus

  alias Subscore.Agents.{
    ParsingAgent,
    ClauseTypingAgent,
    RiskAssessmentAgent,
    NegotiationAgent,
    SummarizationAgent
  }

  @phases [
    {:parsing, ParsingAgent},
    {:clause_typing, ClauseTypingAgent},
    {:risk_assessment, RiskAssessmentAgent},
    {:negotiation, NegotiationAgent},
    {:summarization, SummarizationAgent}
  ]

  # --- Client API ---

  def start_link(args) do
    GenServer.start_link(__MODULE__, args)
  end

  # --- Server Callbacks ---

  @impl true
  def init(args) do
    state = %{
      analysis_id: args.analysis_id,
      contract_id: args.contract_id,
      organization_id: args.organization_id,
      user_id: args.user_id,
      current_phase: nil
    }

    send(self(), :run_pipeline)
    {:ok, state}
  end

  @impl true
  def handle_info(:run_pipeline, state) do
    try do
      case run_pipeline(state) do
        {:ok, _final_state} ->
          {:stop, :normal, state}

        {:error, reason, _pipeline_state} ->
          Logger.error("Analysis #{state.analysis_id} failed: #{inspect(reason)}")
          mark_failed(state.analysis_id, reason)
          {:stop, :normal, state}
      end
    rescue
      e ->
        Logger.error(
          "Analysis #{state.analysis_id} crashed: #{Exception.message(e)}\n#{Exception.format_stacktrace(__STACKTRACE__)}"
        )

        mark_failed(state.analysis_id, Exception.message(e))
        {:stop, :normal, state}
    catch
      :exit, reason ->
        Logger.error("Analysis #{state.analysis_id} exited: #{inspect(reason)}")
        mark_failed(state.analysis_id, inspect(reason))
        {:stop, :normal, state}
    end
  end

  # --- Pipeline Execution ---

  defp run_pipeline(state) do
    # Mark analysis as in_progress
    update_analysis_status(state.analysis_id, "in_progress")
    broadcast_progress(state, :pipeline_started, %{})

    # Load contract for initial pipeline state
    contract = Contracts.get_contract!(state.contract_id)

    pipeline_state = %{
      context: %{
        analysis_id: state.analysis_id,
        contract_id: state.contract_id,
        organization_id: state.organization_id,
        user_id: state.user_id
      },
      contract: %{
        id: contract.id,
        title: contract.title,
        source_file_url: contract.source_file_url,
        raw_text: ""
      },
      clauses: [],
      analysis: %{
        overall_risk_score: nil,
        overall_risk_level: nil,
        summary_text: nil,
        main_themes: [],
        escalation_level: nil
      },
      system: %{current_agent: :init, errors: []}
    }

    run_phases(@phases, pipeline_state, state)
  end

  defp run_phases([], pipeline_state, state) do
    # All phases complete — persist final results, then mark "completed" ONLY if that
    # write actually succeeded.
    #
    # D5 fix: the persist return was previously discarded and "completed" was set
    # unconditionally. persist_final_results/2 uses the non-bang Repo.update, which
    # returns {:error, changeset} rather than raising, so the try/rescue never saw a
    # failed write. Concrete trigger: an escalation_level of "high" fails the
    # changeset's inclusion validation — the write was swallowed, the row kept
    # null/stale risk fields, yet was marked completed while clients were served the
    # in-memory scores. Fail closed: a bad final write marks the analysis failed.
    case persist_final_results(state.analysis_id, pipeline_state) do
      {:ok, _analysis} ->
        update_analysis_status(state.analysis_id, "completed")

        broadcast_progress(state, :analysis_complete, %{
          overall_risk_score: pipeline_state.analysis.overall_risk_score,
          overall_risk_level: pipeline_state.analysis.overall_risk_level
        })

        # Broadcast to org-level topic for Intelligence layer
        case Subscore.Kernel.EventBus.persist_and_broadcast(state.organization_id, "analysis", %{
               type: "analysis.completed",
               source: "pipeline",
               entity_type: "analysis",
               entity_id: state.analysis_id,
               data: %{contract_id: state.contract_id}
             }) do
          {:ok, _event} -> :ok
          {:error, reason} -> Logger.warning("Failed to persist org event: #{inspect(reason)}")
        end

        {:ok, pipeline_state}

      {:error, reason} ->
        Logger.error(
          "Analysis #{state.analysis_id}: final persist failed, not marking completed: #{inspect(reason)}"
        )

        # Let the caller's error handler mark the analysis failed (avoids a double
        # mark_failed); surface a tagged reason for the log.
        {:error, {:final_persist_failed, reason}, pipeline_state}
    end
  end

  defp run_phases([{phase_name, agent_module} | rest], pipeline_state, state) do
    broadcast_progress(state, :phase_started, %{phase: phase_name})
    Logger.info("Analysis #{state.analysis_id}: starting #{phase_name}")

    case agent_module.run(pipeline_state) do
      {:ok, updated_pipeline} ->
        # Save checkpoint after each phase
        save_phase_checkpoint(state.analysis_id, phase_name, updated_pipeline)

        # Persist clause data after relevant phases
        persist_phase_results(state.analysis_id, phase_name, updated_pipeline)

        broadcast_progress(state, :phase_completed, %{phase: phase_name})
        Logger.info("Analysis #{state.analysis_id}: completed #{phase_name}")

        # C2 fix: a scanned/whitespace-only PDF passes the parser's byte_size > 0 guard
        # as {:ok, ""}, the splitter yields [], and with no empty guard the scoring
        # phases produced calculate_overall_score([]) -> 0 -> "low" and the contract
        # was marked "completed" — a parse failure presenting as a successfully
        # analyzed, LOW-risk contract (fail-open). Stop after parsing when no clauses
        # were extracted and fail closed with an actionable reason instead of scoring
        # an empty set. (A distinct "unscored" status + a stored reason string would be
        # a nicer surface but needs a schema/enum migration — flagged, not silently
        # expanded here.)
        if phase_name == :parsing and updated_pipeline.clauses == [] do
          Logger.error(
            "Analysis #{state.analysis_id}: no extractable clauses after parsing " <>
              "(likely a scanned PDF needing OCR) — failing closed, not scoring empty."
          )

          {:error, :no_extractable_text, updated_pipeline}
        else
          run_phases(rest, updated_pipeline, state)
        end

      {:error, reason, failed_state} ->
        save_phase_checkpoint(state.analysis_id, "#{phase_name}_failed", failed_state)

        broadcast_progress(state, :phase_failed, %{
          phase: phase_name,
          reason: "Phase #{phase_name} failed"
        })

        {:error, reason, failed_state}
    end
  end

  # --- Persistence ---

  defp persist_phase_results(analysis_id, :parsing, pipeline_state) do
    # After parsing: insert clause records
    Contracts.create_clauses_batch(analysis_id, pipeline_state.clauses)
  end

  defp persist_phase_results(analysis_id, phase, pipeline_state)
       when phase in [:clause_typing, :risk_assessment, :negotiation] do
    # After classification/risk/negotiation: update clause records
    Contracts.update_clauses_batch(analysis_id, pipeline_state.clauses)
  end

  defp persist_phase_results(_analysis_id, _phase, _pipeline_state), do: :ok

  # Returns {:ok, analysis} | {:error, reason}. The nil branch is an error (not :ok)
  # so the completion gate in run_phases/3 can fail closed on a missing row (D5).
  defp persist_final_results(analysis_id, pipeline_state) do
    case Contracts.get_analysis(analysis_id) do
      nil ->
        {:error, :analysis_not_found}

      analysis ->
        Contracts.update_analysis(analysis, %{
          overall_risk_score: pipeline_state.analysis.overall_risk_score,
          overall_risk_level: pipeline_state.analysis.overall_risk_level,
          escalation_level: pipeline_state.analysis.escalation_level,
          main_themes: pipeline_state.analysis.main_themes,
          summary_text: pipeline_state.analysis.summary_text,
          completed_at: NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
        })
    end
  end

  defp save_phase_checkpoint(analysis_id, phase_name, pipeline_state) do
    # Serialize only essential data (skip raw_text to save space)
    checkpoint_data = %{
      clauses_count: length(pipeline_state.clauses),
      analysis: pipeline_state.analysis,
      system: pipeline_state.system
    }

    Contracts.save_checkpoint(analysis_id, to_string(phase_name), checkpoint_data)
  rescue
    e ->
      Logger.warning("Failed to save checkpoint for #{analysis_id}/#{phase_name}: #{inspect(e)}")
  end

  defp update_analysis_status(analysis_id, status) do
    case Contracts.get_analysis(analysis_id) do
      nil ->
        :ok

      analysis ->
        attrs = %{status: status}

        attrs =
          if status == "in_progress",
            do:
              Map.put(
                attrs,
                :started_at,
                NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
              ),
            else: attrs

        Contracts.update_analysis(analysis, attrs)
    end
  end

  defp mark_failed(analysis_id, _reason) do
    update_analysis_status(analysis_id, "failed")
    broadcast_progress(%{analysis_id: analysis_id, organization_id: nil}, :analysis_failed, %{})
  end

  # --- Broadcasting ---

  defp broadcast_progress(state, event_type, payload) do
    topic = "analysis:#{state.analysis_id}"

    EventBus.broadcast(topic, %{
      type: event_type,
      analysis_id: state.analysis_id,
      payload: payload
    })
  rescue
    _ -> :ok
  end
end
