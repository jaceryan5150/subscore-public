defmodule Subscore.Contracts.Analysis do
  @moduledoc """
  A single analysis run against a contract.

  Tracks the 5-phase pipeline progress (parsing, clause typing, risk assessment,
  negotiation, summarization), the resulting risk scores, and LLM provenance
  metadata (model, prompt version, ruleset version).
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(not_started in_progress completed failed)
  @risk_levels ~w(low medium high critical)
  @escalation_levels ~w(none standard elevated review urgent critical)

  @create_fields [
    :status,
    :overall_risk_score,
    :overall_risk_level,
    :escalation_level,
    :main_themes,
    :summary_text,
    :negotiation_notes,
    :llm_model,
    :prompt_version,
    :ruleset_version,
    :started_at,
    :completed_at,
    :contract_id
  ]

  @update_fields @create_fields -- [:contract_id]

  schema "analyses" do
    # Status
    field :status, :string, default: "not_started"

    # Risk assessment results
    field :overall_risk_score, :integer
    field :overall_risk_level, :string
    field :escalation_level, :string

    # Summary output
    field :main_themes, {:array, :string}, default: []
    field :summary_text, :string
    field :negotiation_notes, :string

    # LLM provenance
    field :llm_model, :string
    field :prompt_version, :string
    field :ruleset_version, :string

    # Timing
    field :started_at, :naive_datetime
    field :completed_at, :naive_datetime

    # Associations
    belongs_to :contract, Subscore.Contracts.Contract, foreign_key: :contract_id
    has_many :clauses, Subscore.Contracts.Clause
    has_many :checkpoints, Subscore.Contracts.AnalysisCheckpoint, foreign_key: :analysis_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @doc "Changeset for creating a new analysis run. Requires a contract reference."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(analysis, attrs) do
    analysis
    |> cast(attrs, @create_fields)
    |> validate_required([:contract_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_optional_inclusion(:overall_risk_level, @risk_levels)
    |> validate_optional_inclusion(:escalation_level, @escalation_levels)
    |> validate_number(:overall_risk_score,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> foreign_key_constraint(:contract_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an in-progress or completed analysis. Cannot change contract."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(analysis, attrs) do
    analysis
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_optional_inclusion(:overall_risk_level, @risk_levels)
    |> validate_optional_inclusion(:escalation_level, @escalation_levels)
    |> validate_number(:overall_risk_score,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
  end

  # Validates inclusion only when the field has a non-nil change.
  # Fields like overall_risk_level and escalation_level start as nil
  # and are populated by the analysis pipeline.
  @spec validate_optional_inclusion(Ecto.Changeset.t(), atom(), [String.t()]) ::
          Ecto.Changeset.t()
  defp validate_optional_inclusion(changeset, field, values) do
    case Ecto.Changeset.get_change(changeset, field) do
      nil -> changeset
      _ -> validate_inclusion(changeset, field, values)
    end
  end
end
