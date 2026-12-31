defmodule Subscore.Contracts.AnalysisCheckpoint do
  @moduledoc """
  A per-phase progress checkpoint for an analysis pipeline phase.

  Checkpoints are immutable — each phase completion saves a snapshot of the
  pipeline state, for observability and audit of a run's progression.

  NOTE: these are progress snapshots, not resume points. The orchestrator is
  `restart: :temporary` and does NOT restart from the latest checkpoint — a
  failed run is re-run from the start. Automated resume-replay is future work (D4).
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @phases ~w(parsing clause_typing risk_assessment negotiation summarization)
  @phase_suffixes ~w(_failed)

  # All valid phase values: base phases + failed variants
  @valid_phases @phases ++
                  Enum.flat_map(@phases, fn p -> Enum.map(@phase_suffixes, &(p <> &1)) end)

  schema "analysis_checkpoints" do
    field :phase, :string
    field :state_snapshot, :string

    belongs_to :analysis, Subscore.Contracts.Analysis, foreign_key: :analysis_id

    timestamps(inserted_at: :created_at, updated_at: false, type: :naive_datetime)
  end

  @doc "Changeset for creating a checkpoint. Requires phase, state snapshot, and analysis."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(checkpoint, attrs) do
    checkpoint
    |> cast(attrs, [:phase, :state_snapshot, :analysis_id])
    |> validate_required([:phase, :state_snapshot, :analysis_id])
    |> validate_inclusion(:phase, @valid_phases)
    |> foreign_key_constraint(:analysis_id)
    |> Subscore.Schema.maybe_put_id()
  end
end
