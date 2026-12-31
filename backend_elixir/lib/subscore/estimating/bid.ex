defmodule Subscore.Estimating.Bid do
  @moduledoc """
  A bid submission derived from an estimate.

  Tracks the bid amount, submission lifecycle (pending through won/lost),
  and competitive intelligence (competitor bids, loss reasons).
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(pending submitted won lost no_bid withdrawn)

  schema "bids" do
    field :bid_amount, :decimal
    field :status, :string, default: "pending"
    field :submitted_to, :string
    field :submitted_date, :naive_datetime
    field :response_date, :naive_datetime
    field :won_date, :naive_datetime
    field :lost_reason, :string
    field :competitor_bid, :decimal
    field :notes, :string
    field :project_id, :string

    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id
    belongs_to :estimate, Subscore.Estimating.Estimate, foreign_key: :estimate_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :bid_amount,
    :status,
    :submitted_to,
    :submitted_date,
    :response_date,
    :won_date,
    :lost_reason,
    :competitor_bid,
    :notes,
    :organization_id,
    :estimate_id,
    :project_id
  ]

  @update_fields @create_fields -- [:organization_id, :estimate_id]

  @doc "Changeset for creating a new bid. Requires amount, org, and estimate."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(bid, attrs) do
    bid
    |> cast(attrs, @create_fields)
    |> validate_required([:bid_amount, :status, :organization_id, :estimate_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:bid_amount, greater_than_or_equal_to: 0)
    |> validate_number(:competitor_bid, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:estimate_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing bid. Cannot change org or estimate."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(bid, attrs) do
    bid
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:bid_amount, greater_than_or_equal_to: 0)
    |> validate_number(:competitor_bid, greater_than_or_equal_to: 0)
  end
end
