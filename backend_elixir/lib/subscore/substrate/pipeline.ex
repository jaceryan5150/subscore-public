defmodule Subscore.Substrate.Pipeline do
  @moduledoc """
  GenServer orchestrator for the substrate document processing pipeline.

  Manages state, checkpoints (via SubstrateEvents), and phase sequencing.
  Phases run sequentially: extract -> classify -> tag_and_embed -> finalize.
  Independent phases (entity tagging + embedding) run in parallel via Task.async.
  Checkpoint recovery queries existing events by correlation_id to skip
  completed phases on restart.
  """
  use GenServer, restart: :transient

  alias Subscore.Substrate.Pipeline.{Extractor, TypeRouter, EntityTagger, Embedder}
  alias Subscore.Kernel.EventBus
  alias Subscore.Substrate

  require Logger

  @phases [:extract, :classify, :tag_and_embed, :finalize]

  @milestone_map %{
    extract: "document.extracted",
    classify: "document.classified",
    tag_and_embed: "document.tagged",
    finalize: "document.linked"
  }

  # --- Client API ---

  @doc "Start a pipeline process for a document."
  @spec start_link(map()) :: GenServer.on_start()
  def start_link(args) do
    GenServer.start_link(__MODULE__, args)
  end

  # --- Server Callbacks ---

  @impl true
  def init(args) do
    document_id = Map.fetch!(args, :document_id)
    organization_id = Map.fetch!(args, :organization_id)
    user_id = Map.get(args, :user_id)
    project_id = Map.get(args, :project_id)
    correlation_id = Map.get(args, :correlation_id, Ecto.UUID.generate())

    case Substrate.get_document(document_id) do
      nil ->
        Logger.error("Pipeline: document #{document_id} not found")
        {:stop, {:error, :document_not_found}}

      document ->
        resume_phase = determine_resume_phase(organization_id, correlation_id)

        state = %{
          context: %{
            document_id: document_id,
            organization_id: organization_id,
            user_id: user_id,
            project_id: project_id,
            correlation_id: correlation_id
          },
          document: %{
            source_file_url: document.storage_key,
            filename: document.original_filename,
            document_type: document.document_type || "unknown",
            classification_confidence: document.classification_confidence || 0.0
          },
          extraction: %{},
          type_results: %{drawing_sheets: [], conflicts: [], metadata: %{}},
          entities: [],
          embedding: %{},
          system: %{
            errors: [],
            resume_phase: resume_phase,
            started_at: DateTime.utc_now()
          },
          _document_record: document
        }

        Logger.info(
          "Pipeline: starting for document #{document_id} " <>
            "(correlation=#{correlation_id}, resume=#{resume_phase || "beginning"})"
        )

        send(self(), :run_pipeline)
        {:ok, state}
    end
  end

  @impl true
  def handle_info(:run_pipeline, state) do
    state = run_pipeline(state)
    {:stop, :normal, state}
  end

  # --- Pipeline Execution ---

  @spec run_pipeline(map()) :: map()
  defp run_pipeline(state) do
    resume_phase = state.system.resume_phase
    phases_to_run = phases_from(resume_phase)

    Enum.reduce_while(phases_to_run, state, fn phase, acc ->
      broadcast_progress(acc, phase, "started")

      case run_phase(phase, acc) do
        {:ok, updated_state} ->
          broadcast_progress(updated_state, phase, "completed")
          {:cont, updated_state}

        {:error, reason, updated_state} ->
          Logger.error("Pipeline: phase #{phase} failed — #{inspect(reason)}")
          broadcast_progress(updated_state, phase, "failed")
          handle_phase_failure(updated_state, phase, reason)
      end
    end)
  end

  # --- Phase Runners ---

  @spec run_phase(atom(), map()) :: {:ok, map()} | {:error, term(), map()}
  defp run_phase(:extract, state) do
    case Extractor.run(state) do
      {:ok, state} ->
        persist_milestone(state, "document.extracted", %{
          page_count: get_in(state, [:extraction, :page_count])
        })

        {:ok, state}

      {:error, reason, state} ->
        {:error, reason, state}
    end
  end

  defp run_phase(:classify, state) do
    {:ok, state} = TypeRouter.run(state)
    doc_record = state._document_record

    {:ok, updated_doc} =
      Substrate.classify_document(doc_record, %{
        document_type: state.document.document_type,
        classification_confidence: state.document.classification_confidence,
        classified_at: DateTime.utc_now(),
        status: "classified"
      })

    persist_milestone(state, "document.classified", %{
      document_type: state.document.document_type,
      confidence: state.document.classification_confidence
    })

    state = %{state | _document_record: updated_doc}

    # If drawing, persist sheets
    if state.document.document_type == "drawing" do
      sheets = state.type_results.drawing_sheets

      if sheets != [] do
        project_id = state.context.project_id
        org_id = state.context.organization_id

        case Substrate.batch_create_drawing_sheets(project_id, org_id, sheets) do
          {:ok, _saved} ->
            persist_milestone(state, "drawing.indexed", %{sheet_count: length(sheets)})

          {:error, idx, changeset} ->
            Logger.warning(
              "Pipeline: drawing sheet batch failed at index #{idx}: #{inspect(changeset.errors)}"
            )
        end
      end
    end

    {:ok, state}
  end

  defp run_phase(:tag_and_embed, state) do
    tag_task = Task.async(fn -> EntityTagger.run(state) end)
    embed_task = Task.async(fn -> Embedder.run(state) end)

    tag_result = Task.await(tag_task, 60_000)
    embed_result = Task.await(embed_task, 60_000)

    case {tag_result, embed_result} do
      {{:ok, tag_state}, {:ok, embed_state}} ->
        merged =
          state
          |> Map.put(:entities, tag_state[:entities] || [])
          |> Map.put(:embedding, embed_state[:embedding] || %{})
          |> update_in([:system, :errors], fn existing ->
            existing ++
              (get_in(tag_state, [:system, :errors]) || []) ++
              (get_in(embed_state, [:system, :errors]) || [])
          end)

        if merged.entities != [] do
          persist_milestone(merged, "document.tagged", %{entity_count: length(merged.entities)})
        end

        if merged.embedding != %{} do
          persist_milestone(merged, "document.embedded", %{
            chunk_count: Map.get(merged.embedding, :chunk_count, 0)
          })
        end

        {:ok, merged}

      {{:error, tag_reason, _}, {:error, embed_reason, _}} ->
        # Both failed — this is the only case where tag_and_embed fails the pipeline
        {:error, {:both_failed, tag: tag_reason, embed: embed_reason}, state}

      {{:ok, tag_state}, {:error, _reason, _}} ->
        merged =
          state
          |> Map.put(:entities, tag_state[:entities] || [])
          |> update_in([:system, :errors], fn existing ->
            existing ++ (get_in(tag_state, [:system, :errors]) || [])
          end)

        {:ok, merged}

      {{:error, _reason, _}, {:ok, embed_state}} ->
        merged =
          state
          |> Map.put(:embedding, embed_state[:embedding] || %{})
          |> update_in([:system, :errors], fn existing ->
            existing ++ (get_in(embed_state, [:system, :errors]) || [])
          end)

        {:ok, merged}
    end
  end

  defp run_phase(:finalize, state) do
    doc_record = state._document_record

    # Update metadata if we have type_results
    metadata = state.type_results[:metadata] || %{}

    if metadata != %{} do
      Substrate.update_document_metadata(doc_record, metadata)
    end

    {:ok, updated_doc} = Substrate.update_document_status(doc_record, "complete")

    persist_milestone(state, "document.linked", %{
      entity_count: length(state.entities),
      error_count: length(state.system.errors),
      duration_ms: DateTime.diff(DateTime.utc_now(), state.system.started_at, :millisecond)
    })

    Logger.info(
      "Pipeline: completed for document #{state.context.document_id} " <>
        "(#{length(state.system.errors)} non-fatal errors)"
    )

    {:ok, %{state | _document_record: updated_doc}}
  end

  # --- Checkpoint Recovery ---

  @spec determine_resume_phase(String.t(), String.t()) :: atom() | nil
  defp determine_resume_phase(org_id, correlation_id) do
    events = Substrate.list_events(org_id, correlation_id: correlation_id, limit: 100)
    completed_types = MapSet.new(events, & &1.type)

    # Walk phases in reverse to find the last completed milestone
    @phases
    |> Enum.reverse()
    |> Enum.find_value(fn phase ->
      milestone = Map.get(@milestone_map, phase)

      if MapSet.member?(completed_types, milestone) do
        # Return the NEXT phase after this completed one
        next_phase_after(phase)
      end
    end)
  end

  @spec next_phase_after(atom()) :: atom() | nil
  defp next_phase_after(phase) do
    case Enum.drop_while(@phases, &(&1 != phase)) do
      [_current, next | _] -> next
      # Last phase completed — nothing left to run
      _ -> :done
    end
  end

  @spec phases_from(atom() | nil | :done) :: [atom()]
  defp phases_from(nil), do: @phases
  defp phases_from(:done), do: []

  defp phases_from(resume_phase) do
    Enum.drop_while(@phases, &(&1 != resume_phase))
  end

  # --- Helpers ---

  @spec persist_milestone(map(), String.t(), map()) :: :ok
  defp persist_milestone(state, event_type, data) do
    EventBus.persist_and_broadcast(
      state.context.organization_id,
      "substrate",
      %{
        type: event_type,
        source: "pipeline",
        entity_type: "document",
        entity_id: state.context.document_id,
        data: data,
        correlation_id: state.context.correlation_id
      }
    )

    :ok
  end

  @spec broadcast_progress(map(), atom(), String.t()) :: :ok
  defp broadcast_progress(state, phase, status) do
    topic = EventBus.org_topic(state.context.organization_id, "substrate")

    EventBus.broadcast(topic, %{
      type: "phase:#{status}",
      correlation_id: state.context.correlation_id,
      data: %{
        phase: phase,
        document_id: state.context.document_id,
        message: "Phase #{phase} #{status}"
      }
    })

    :ok
  end

  @spec handle_phase_failure(map(), atom(), term()) :: {:halt, map()}
  defp handle_phase_failure(state, phase, reason) do
    doc_record = state._document_record
    Substrate.update_document_status(doc_record, "failed")

    persist_milestone(state, "document.linked", %{
      failed_phase: phase,
      error: inspect(reason)
    })

    {:halt, state}
  end
end
