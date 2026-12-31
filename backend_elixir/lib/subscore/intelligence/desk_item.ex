defmodule Subscore.Intelligence.DeskItem do
  @moduledoc """
  An item surfaced on the user's desk because it needs attention.

  Desk items are promoted from across all projects based on urgency.
  They represent actionable intelligence: a high-risk clause, an
  approaching deadline, a revision conflict. The desk doesn't respect
  project boundaries — it surfaces what matters NOW.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @item_types ~w(risk_alert deadline_approaching conflict_detected pattern_insight action_required)
  @source_types ~w(contract analysis clause estimate project drawing document)
  @statuses ~w(active dismissed resolved expired)

  schema "desk_items" do
    field :title, :string
    field :description, :string
    field :urgency_score, :float, default: 0.0
    field :item_type, :string
    field :source_type, :string
    field :source_id, :string
    field :status, :string, default: "active"
    field :dismissed_at, :utc_datetime_usec
    field :expires_at, :utc_datetime_usec
    field :metadata, :map, default: %{}

    belongs_to :organization, Subscore.Accounts.Organization
    belongs_to :user, Subscore.Accounts.User
    belongs_to :project, Subscore.Projects.Project

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for creating a desk item."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(desk_item, attrs) do
    desk_item
    |> cast(attrs, [
      :organization_id,
      :user_id,
      :title,
      :description,
      :urgency_score,
      :item_type,
      :source_type,
      :source_id,
      :project_id,
      :status,
      :expires_at,
      :metadata
    ])
    |> validate_required([
      :organization_id,
      :title,
      :urgency_score,
      :item_type,
      :source_type,
      :source_id
    ])
    |> validate_inclusion(:item_type, @item_types)
    |> validate_inclusion(:source_type, @source_types)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:urgency_score,
      greater_than_or_equal_to: 0.0,
      less_than_or_equal_to: 100.0
    )
    |> foreign_key_constraint(:organization_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for dismissing a desk item."
  @spec dismiss_changeset(t()) :: Ecto.Changeset.t()
  def dismiss_changeset(desk_item) do
    desk_item
    |> change(%{status: "dismissed", dismissed_at: DateTime.utc_now()})
  end
end
