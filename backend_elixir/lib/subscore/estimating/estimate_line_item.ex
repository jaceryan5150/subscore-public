defmodule Subscore.Estimating.EstimateLineItem do
  @moduledoc """
  An atomic cost entry within an estimate.

  Each line item represents a single material, labor, equipment, or
  subcontract cost. Quantities and unit costs produce category totals;
  those roll up into the parent section and estimate totals.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  schema "estimate_line_items" do
    field :code, :string
    field :description, :string
    field :uom, :string, default: "EA"
    field :quantity, :decimal

    # Cost breakdowns
    field :material_unit_cost, :decimal
    field :material_total, :decimal
    field :labor_unit_cost, :decimal
    field :labor_total, :decimal
    field :labor_hours, :decimal
    field :equipment_unit_cost, :decimal
    field :equipment_total, :decimal
    field :subcontract_total, :decimal
    field :other_unit_cost, :decimal
    field :other_total, :decimal
    field :line_total, :decimal

    field :sort_order, :integer
    field :notes, :string

    belongs_to :estimate, Subscore.Estimating.Estimate, foreign_key: :estimate_id
    belongs_to :section, Subscore.Estimating.EstimateSection, foreign_key: :section_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :code,
    :description,
    :uom,
    :quantity,
    :material_unit_cost,
    :material_total,
    :labor_unit_cost,
    :labor_total,
    :labor_hours,
    :equipment_unit_cost,
    :equipment_total,
    :subcontract_total,
    :other_unit_cost,
    :other_total,
    :line_total,
    :sort_order,
    :notes,
    :estimate_id,
    :section_id
  ]

  @update_fields @create_fields -- [:estimate_id]

  @doc "Changeset for creating a new line item. Requires description and estimate."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(line_item, attrs) do
    line_item
    |> cast(attrs, @create_fields)
    |> validate_required([:description, :estimate_id])
    |> validate_number(:quantity, greater_than: 0)
    |> validate_number(:material_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:material_total, greater_than_or_equal_to: 0)
    |> validate_number(:labor_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:labor_total, greater_than_or_equal_to: 0)
    |> validate_number(:labor_hours, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_total, greater_than_or_equal_to: 0)
    |> validate_number(:subcontract_total, greater_than_or_equal_to: 0)
    |> validate_number(:other_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:other_total, greater_than_or_equal_to: 0)
    |> validate_number(:line_total, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:estimate_id)
    |> foreign_key_constraint(:section_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing line item. Cannot change estimate."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(line_item, attrs) do
    line_item
    |> cast(attrs, @update_fields)
    |> validate_number(:quantity, greater_than: 0)
    |> validate_number(:material_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:material_total, greater_than_or_equal_to: 0)
    |> validate_number(:labor_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:labor_total, greater_than_or_equal_to: 0)
    |> validate_number(:labor_hours, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_total, greater_than_or_equal_to: 0)
    |> validate_number(:subcontract_total, greater_than_or_equal_to: 0)
    |> validate_number(:other_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:other_total, greater_than_or_equal_to: 0)
    |> validate_number(:line_total, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:section_id)
  end
end
