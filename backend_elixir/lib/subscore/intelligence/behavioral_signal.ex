defmodule Subscore.Intelligence.BehavioralSignal do
  @moduledoc """
  A raw behavioral signal captured from user interactions.

  Signals are collected from day one but not computed on until Phase 2E.
  They record what the user clicks, how long they spend, what they dismiss,
  and what they engage with. The SignalCollector GenServer batches these
  to avoid per-click database writes.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @signal_types ~w(
    card_clicked card_dismissed insight_engaged insight_dismissed
    detail_viewed time_spent document_uploaded question_asked
    project_opened search_performed
  )

  @doc "Returns the list of valid signal types."
  @spec signal_types() :: [String.t()]
  def signal_types, do: @signal_types

  schema "behavioral_signals" do
    field :signal_type, :string
    field :entity_type, :string
    field :entity_id, :string
    field :value, :map, default: %{}

    belongs_to :organization, Subscore.Accounts.Organization
    belongs_to :user, Subscore.Accounts.User

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for recording a behavioral signal."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(signal, attrs) do
    signal
    |> cast(attrs, [:organization_id, :user_id, :signal_type, :entity_type, :entity_id, :value])
    |> validate_required([:organization_id, :user_id, :signal_type])
    |> validate_inclusion(:signal_type, @signal_types)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:user_id)
    |> Subscore.Schema.maybe_put_id()
  end
end
