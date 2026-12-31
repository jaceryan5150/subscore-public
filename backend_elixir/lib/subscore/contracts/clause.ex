defmodule Subscore.Contracts.Clause do
  @moduledoc """
  An extracted provision from a contract document.

  Each clause is identified by its index within an analysis and carries
  classification (clause_type), LLM-assessed risk scoring, rules engine
  adjustments, and a two-tier surgical edit system (safe edit at 85-95%
  acceptance, stretch edit at 60-80%).
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @risk_levels ~w(low medium high critical)

  @all_fields [
    :index,
    :heading,
    :text,
    :page_start,
    :page_end,
    :section_id,
    :clause_type,
    :sub_type,
    :llm_risk_level,
    :llm_risk_score,
    :llm_explanation,
    :adjusted_risk_score,
    :adjusted_risk_level,
    :rule_hits,
    :tags,
    :qa_flags,
    :suggested_revision,
    :negotiation_points,
    :safe_edit_text,
    :safe_edit_rationale,
    :safe_edit_confidence,
    :stretch_edit_text,
    :stretch_edit_rationale,
    :stretch_edit_confidence,
    :edit_strategy,
    :changed_phrases,
    :analysis_id
  ]

  @update_fields @all_fields -- [:analysis_id]

  schema "clauses" do
    # Identity
    field :index, :integer
    field :heading, :string
    field :text, :string
    field :page_start, :integer
    field :page_end, :integer
    field :section_id, :string

    # Classification
    field :clause_type, :string
    field :sub_type, :string

    # LLM risk assessment
    field :llm_risk_level, :string
    field :llm_risk_score, :integer
    field :llm_explanation, :string

    # Adjusted risk. NOTE (C3): this backend is LLM-only — there is no rules engine
    # here, so rule_hits is always [] and adjusted_* mirror the LLM score unchanged.
    # The TypeScript backend is canonical for rules-adjusted scoring
    # (clamp(llm + ruleAdjustment)). These fields are kept for cross-backend API
    # parity, not because a rules layer runs in this backend.
    field :rule_hits, {:array, :string}, default: []
    field :tags, {:array, :string}, default: []
    field :adjusted_risk_score, :integer
    field :adjusted_risk_level, :string

    # Negotiation output
    field :suggested_revision, :string
    field :negotiation_points, :string

    # Two-tier surgical edit system
    field :safe_edit_text, :string
    field :safe_edit_rationale, :string
    field :safe_edit_confidence, :integer
    field :stretch_edit_text, :string
    field :stretch_edit_rationale, :string
    field :stretch_edit_confidence, :integer

    # Edit metadata
    field :edit_strategy, :string
    field :changed_phrases, {:array, :string}, default: []

    # QA flags
    field :qa_flags, {:array, :string}, default: []

    # Associations
    belongs_to :analysis, Subscore.Contracts.Analysis, foreign_key: :analysis_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @doc "Changeset for creating a new clause. Requires index, text, and analysis reference."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(clause, attrs) do
    clause
    |> cast(attrs, @all_fields)
    |> validate_required([:index, :text, :analysis_id])
    |> validate_number(:index, greater_than_or_equal_to: 0)
    |> validate_optional_inclusion(:llm_risk_level, @risk_levels)
    |> validate_optional_inclusion(:adjusted_risk_level, @risk_levels)
    |> validate_number(:llm_risk_score, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:adjusted_risk_score,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:safe_edit_confidence,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:stretch_edit_confidence,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating clause data from the analysis pipeline. Cannot change analysis."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(clause, attrs) do
    clause
    |> cast(attrs, @update_fields)
    |> validate_optional_inclusion(:llm_risk_level, @risk_levels)
    |> validate_optional_inclusion(:adjusted_risk_level, @risk_levels)
    |> validate_number(:llm_risk_score, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:adjusted_risk_score,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:safe_edit_confidence,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:stretch_edit_confidence,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
  end

  # Validates inclusion only when the field has a non-nil change.
  # Risk levels and confidence scores start nil and get populated
  # progressively through the analysis pipeline phases.
  @spec validate_optional_inclusion(Ecto.Changeset.t(), atom(), [String.t()]) ::
          Ecto.Changeset.t()
  defp validate_optional_inclusion(changeset, field, values) do
    case Ecto.Changeset.get_change(changeset, field) do
      nil -> changeset
      _ -> validate_inclusion(changeset, field, values)
    end
  end
end
