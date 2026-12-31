defmodule Subscore.Estimating.EstimateSection do
  @moduledoc """
  A grouping of line items within an estimate.

  Sections organize cost categories (e.g. Rough-In, Finish, Controls)
  and carry aggregated totals computed from their child line items.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  schema "estimate_sections" do
    field :name, :string
    field :description, :string
    field :sort_order, :integer

    # Aggregated totals (computed from line items)
    field :material_total, :decimal
    field :labor_total, :decimal
    field :equipment_total, :decimal
    field :subcontract_total, :decimal
    field :other_total, :decimal
    field :section_total, :decimal

    belongs_to :estimate, Subscore.Estimating.Estimate, foreign_key: :estimate_id

    has_many :line_items, Subscore.Estimating.EstimateLineItem, foreign_key: :section_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :name,
    :description,
    :sort_order,
    :material_total,
    :labor_total,
    :equipment_total,
    :subcontract_total,
    :other_total,
    :section_total,
    :estimate_id
  ]

  @update_fields @create_fields -- [:estimate_id]

  @doc "Changeset for creating a new section. Requires name and estimate."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(section, attrs) do
    section
    |> cast(attrs, @create_fields)
    |> validate_required([:name, :estimate_id])
    |> validate_number(:sort_order, greater_than_or_equal_to: 0)
    |> validate_number(:material_total, greater_than_or_equal_to: 0)
    |> validate_number(:labor_total, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_total, greater_than_or_equal_to: 0)
    |> validate_number(:subcontract_total, greater_than_or_equal_to: 0)
    |> validate_number(:other_total, greater_than_or_equal_to: 0)
    |> validate_number(:section_total, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:estimate_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing section. Cannot change estimate."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(section, attrs) do
    section
    |> cast(attrs, @update_fields)
    |> validate_number(:sort_order, greater_than_or_equal_to: 0)
    |> validate_number(:material_total, greater_than_or_equal_to: 0)
    |> validate_number(:labor_total, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_total, greater_than_or_equal_to: 0)
    |> validate_number(:subcontract_total, greater_than_or_equal_to: 0)
    |> validate_number(:other_total, greater_than_or_equal_to: 0)
    |> validate_number(:section_total, greater_than_or_equal_to: 0)
  end
end
