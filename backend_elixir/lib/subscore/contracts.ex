defmodule Subscore.Contracts do
  @moduledoc """
  The Contracts bounded context.

  Manages contract upload, analysis pipeline orchestration, clause extraction,
  and per-phase progress checkpoints. All contract queries are scoped by
  organization_id for multi-tenant isolation.

  NOTE: checkpoints are progress/observability snapshots, not resume points.
  Automated crash-recovery resume is not implemented — the analysis orchestrator
  is `restart: :temporary` and a failed run is re-run from the start (D4).
  """
  import Ecto.Query
  alias Subscore.Repo
  alias Subscore.Contracts.{Contract, Analysis, AnalysisCheckpoint, Clause}

  # --- Contracts ---

  @doc "Create a new contract record for an uploaded document."
  @spec create_contract(map()) :: {:ok, Contract.t()} | {:error, Ecto.Changeset.t()}
  def create_contract(attrs) do
    %Contract{}
    |> Contract.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Create a draft contract from generation results."
  @spec create_draft_contract(map()) :: {:ok, Contract.t()} | {:error, Ecto.Changeset.t()}
  def create_draft_contract(attrs) do
    attrs
    |> Map.put(:status, "draft")
    |> Map.put(:file_type, "generated")
    |> Map.put_new(:file_size_bytes, 0)
    |> create_contract()
  end

  @doc "Get a contract by ID. Raises if not found."
  @spec get_contract!(String.t()) :: Contract.t()
  def get_contract!(id), do: Repo.get!(Contract, id)

  @doc "Get a contract by ID. Returns nil if not found."
  @spec get_contract(String.t()) :: Contract.t() | nil
  def get_contract(id), do: Repo.get(Contract, id)

  @doc "List contracts for an organization, ordered by most recent first."
  @spec list_contracts(String.t(), keyword()) :: [Contract.t()]
  def list_contracts(organization_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 20)
    offset = Keyword.get(opts, :offset, 0)

    Contract
    |> where(organization_id: ^organization_id)
    |> order_by(desc: :created_at)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  @doc "Delete a contract."
  @spec delete_contract(Contract.t()) :: {:ok, Contract.t()} | {:error, Ecto.Changeset.t()}
  def delete_contract(%Contract{} = contract) do
    Repo.delete(contract)
  end

  @doc "Update a contract's mutable fields."
  @spec update_contract(Contract.t(), map()) :: {:ok, Contract.t()} | {:error, Ecto.Changeset.t()}
  def update_contract(%Contract{} = contract, attrs) do
    contract
    |> Contract.update_changeset(attrs)
    |> Repo.update()
  end

  # --- Analyses ---

  @doc "Create a new analysis run for a contract."
  @spec create_analysis(map()) :: {:ok, Analysis.t()} | {:error, Ecto.Changeset.t()}
  def create_analysis(attrs) do
    %Analysis{}
    |> Analysis.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Get an analysis by ID. Raises if not found."
  @spec get_analysis!(String.t()) :: Analysis.t()
  def get_analysis!(id), do: Repo.get!(Analysis, id)

  @doc "Get an analysis by ID. Returns nil if not found."
  @spec get_analysis(String.t()) :: Analysis.t() | nil
  def get_analysis(id), do: Repo.get(Analysis, id)

  @doc "Get an analysis with its parent contract preloaded."
  @spec get_analysis_with_contract(String.t()) :: Analysis.t() | nil
  def get_analysis_with_contract(analysis_id) do
    Analysis
    |> Repo.get(analysis_id)
    |> Repo.preload(:contract)
  end

  @doc "Update an in-progress analysis with pipeline results."
  @spec update_analysis(Analysis.t(), map()) :: {:ok, Analysis.t()} | {:error, Ecto.Changeset.t()}
  def update_analysis(%Analysis{} = analysis, attrs) do
    analysis
    |> Analysis.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "List all analysis runs for a contract, most recent first."
  @spec list_analyses(String.t()) :: [Analysis.t()]
  def list_analyses(contract_id) do
    Analysis
    |> where(contract_id: ^contract_id)
    |> order_by(desc: :created_at)
    |> Repo.all()
  end

  # --- Clauses ---

  @doc "List clauses for an analysis, ordered by index."
  @spec list_clauses(String.t(), keyword()) :: [Clause.t()]
  def list_clauses(analysis_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 100)
    offset = Keyword.get(opts, :offset, 0)

    Clause
    |> where(analysis_id: ^analysis_id)
    |> order_by(:index)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  @doc "Get a clause by ID. Raises if not found."
  @spec get_clause!(String.t()) :: Clause.t()
  def get_clause!(id), do: Repo.get!(Clause, id)

  @doc "Insert multiple clauses in a single batch operation."
  @spec create_clauses_batch(String.t(), [map()]) :: {non_neg_integer(), nil | [term()]}
  def create_clauses_batch(analysis_id, clause_maps) when is_list(clause_maps) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    entries =
      Enum.map(clause_maps, fn clause ->
        %{
          id: Subscore.Schema.generate_id(),
          analysis_id: analysis_id,
          index: clause[:index] || clause["index"],
          heading: clause[:heading] || clause["heading"],
          text: clause[:text] || clause["text"],
          created_at: now,
          updated_at: now
        }
      end)

    Repo.insert_all(Clause, entries)
  end

  @doc "Update multiple clauses with data from agent pipeline maps."
  @spec update_clauses_batch(String.t(), [map()]) :: :ok
  def update_clauses_batch(analysis_id, clause_maps) when is_list(clause_maps) do
    Enum.each(clause_maps, fn clause_map ->
      index = clause_map[:index] || clause_map["index"]

      case Repo.one(from c in Clause, where: c.analysis_id == ^analysis_id and c.index == ^index) do
        nil ->
          :skip

        clause ->
          attrs = clause_map_to_attrs(clause_map)
          clause |> Clause.update_changeset(attrs) |> Repo.update!()
      end
    end)
  end

  @spec clause_map_to_attrs(map()) :: map()
  defp clause_map_to_attrs(m) do
    %{
      clause_type: m[:clause_type],
      sub_type: m[:sub_type],
      llm_risk_score: m[:llm_risk_score],
      llm_risk_level: m[:llm_risk_level],
      llm_explanation: m[:llm_explanation],
      adjusted_risk_score: m[:adjusted_risk_score],
      adjusted_risk_level: m[:adjusted_risk_level],
      safe_edit_text: m[:safe_edit_text],
      safe_edit_rationale: m[:safe_edit_rationale],
      safe_edit_confidence: m[:safe_edit_confidence],
      stretch_edit_text: m[:stretch_edit_text],
      stretch_edit_rationale: m[:stretch_edit_rationale],
      stretch_edit_confidence: m[:stretch_edit_confidence],
      edit_strategy: m[:edit_strategy],
      changed_phrases: m[:changed_phrases],
      negotiation_points: m[:negotiation_points]
    }
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)
    |> Map.new()
  end

  # --- Checkpoints ---

  @doc "Save a phase checkpoint with serialized pipeline state."
  @spec save_checkpoint(String.t(), String.t(), map()) ::
          {:ok, AnalysisCheckpoint.t()} | {:error, Ecto.Changeset.t()}
  def save_checkpoint(analysis_id, phase, state_map) do
    %AnalysisCheckpoint{}
    |> AnalysisCheckpoint.create_changeset(%{
      analysis_id: analysis_id,
      phase: phase,
      state_snapshot: Jason.encode!(state_map)
    })
    |> Repo.insert()
  end

  @doc "Get the latest checkpoint for an analysis."
  @spec get_latest_checkpoint(String.t()) :: AnalysisCheckpoint.t() | nil
  def get_latest_checkpoint(analysis_id) do
    AnalysisCheckpoint
    |> where(analysis_id: ^analysis_id)
    |> order_by(desc: :created_at)
    |> limit(1)
    |> Repo.one()
  end

  @doc "Count checkpoints for an analysis."
  @spec count_checkpoints(String.t()) :: non_neg_integer()
  def count_checkpoints(analysis_id) do
    AnalysisCheckpoint
    |> where(analysis_id: ^analysis_id)
    |> Repo.aggregate(:count)
  end
end
