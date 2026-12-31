defmodule Subscore.Estimating.UnitCostEntry do
  @moduledoc """
  A historical unit cost record in the organization's cost library.

  Stores per-unit pricing for materials, labor, and equipment. As
  projects close out, actual costs feed back into the library,
  improving estimate accuracy over time.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @categories ~w(material labor equipment subcontract general)

  schema "unit_cost_library" do
    field :code, :string
    field :description, :string
    field :uom, :string
    field :category, :string
    field :material_unit_cost, :decimal
    field :labor_unit_cost, :decimal
    field :labor_hours_per_unit, :decimal
    field :equipment_unit_cost, :decimal
    field :sample_count, :integer
    field :source, :string

    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :code,
    :description,
    :uom,
    :category,
    :material_unit_cost,
    :labor_unit_cost,
    :labor_hours_per_unit,
    :equipment_unit_cost,
    :sample_count,
    :source,
    :organization_id
  ]

  @update_fields @create_fields -- [:organization_id]

  @doc "Returns the list of valid categories."
  @spec categories() :: [String.t()]
  def categories, do: @categories

  @doc "Changeset for creating a new unit cost entry. Requires description, UOM, and org."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(entry, attrs) do
    entry
    |> cast(attrs, @create_fields)
    |> validate_required([:description, :uom, :organization_id])
    |> validate_inclusion(:category, @categories)
    |> validate_number(:material_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:labor_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:labor_hours_per_unit, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:sample_count, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:organization_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing unit cost entry. Cannot change org."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(entry, attrs) do
    entry
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:category, @categories)
    |> validate_number(:material_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:labor_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:labor_hours_per_unit, greater_than_or_equal_to: 0)
    |> validate_number(:equipment_unit_cost, greater_than_or_equal_to: 0)
    |> validate_number(:sample_count, greater_than_or_equal_to: 0)
  end
end
