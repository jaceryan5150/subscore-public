defmodule Subscore.Estimating.Estimate do
  @moduledoc """
  An estimate for a construction project scope of work.

  Tracks line items organized by sections, with configurable markup
  percentages (overhead, profit, tax) applied to the subtotal.
  Confidence intervals are populated by the estimating agent based
  on historical cost data similarity.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(draft in_progress complete)

  schema "estimates" do
    # Identity
    field :name, :string
    field :description, :string
    field :estimate_number, :string
    field :job_name, :string
    field :gc_name, :string
    field :owner_name, :string

    # Location
    field :address, :string
    field :city, :string
    field :state, :string

    # Dates
    field :bid_date, :naive_datetime
    field :due_date, :naive_datetime
    field :bid_due_date, :date

    # Financial
    field :subtotal, :decimal
    field :markup_total, :decimal
    field :grand_total, :decimal
    field :overhead_percent, :decimal
    field :profit_percent, :decimal
    field :tax_percent, :decimal

    # Status & notes
    field :status, :string, default: "draft"
    field :notes, :string

    # Confidence
    field :confidence_low, :float
    field :confidence_high, :float
    field :confidence_basis, :string

    # Optional project link
    field :project_id, :string

    # Associations
    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id
    belongs_to :created_by, Subscore.Accounts.User, foreign_key: :created_by_user_id

    has_many :sections, Subscore.Estimating.EstimateSection
    has_many :line_items, Subscore.Estimating.EstimateLineItem
    has_one :bid, Subscore.Estimating.Bid

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :name,
    :description,
    :estimate_number,
    :job_name,
    :gc_name,
    :owner_name,
    :address,
    :city,
    :state,
    :bid_date,
    :due_date,
    :bid_due_date,
    :subtotal,
    :markup_total,
    :grand_total,
    :overhead_percent,
    :profit_percent,
    :tax_percent,
    :status,
    :notes,
    :confidence_low,
    :confidence_high,
    :confidence_basis,
    :organization_id,
    :created_by_user_id,
    :project_id
  ]

  @update_fields @create_fields -- [:organization_id, :created_by_user_id]

  @doc "Changeset for creating a new estimate. Requires name, org, and creator."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(estimate, attrs) do
    estimate
    |> cast(attrs, @create_fields)
    |> validate_required([:name, :organization_id, :created_by_user_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:overhead_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> validate_number(:profit_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> validate_number(:tax_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> validate_number(:subtotal, greater_than_or_equal_to: 0)
    |> validate_number(:markup_total, greater_than_or_equal_to: 0)
    |> validate_number(:grand_total, greater_than_or_equal_to: 0)
    |> validate_number(:confidence_low, greater_than_or_equal_to: 0)
    |> validate_number(:confidence_high, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:created_by_user_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing estimate. Cannot change org or creator."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(estimate, attrs) do
    estimate
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:overhead_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> validate_number(:profit_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> validate_number(:tax_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> validate_number(:subtotal, greater_than_or_equal_to: 0)
    |> validate_number(:markup_total, greater_than_or_equal_to: 0)
    |> validate_number(:grand_total, greater_than_or_equal_to: 0)
    |> validate_number(:confidence_low, greater_than_or_equal_to: 0)
    |> validate_number(:confidence_high, greater_than_or_equal_to: 0)
  end
end
