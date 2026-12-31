defmodule Subscore.Projects.ChangeOrder do
  @moduledoc """
  A contract modification on a construction project.

  Change orders track cost and schedule impact, require approval,
  and are auto-numbered sequentially per project (e.g. CO-001).
  Impact analysis is stored as JSONB for flexible AI-generated content.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(draft submitted approved rejected)

  schema "change_orders" do
    field :co_number, :string
    field :title, :string
    field :description, :string
    field :reason, :string
    field :status, :string, default: "draft"
    field :amount, :decimal, default: Decimal.new(0)
    field :markup_percent, :decimal
    field :days_added, :integer
    field :impact_analysis, :map
    field :approved_by, :string
    field :approved_at, :naive_datetime

    belongs_to :project, Subscore.Projects.Project, foreign_key: :project_id
    belongs_to :contract, Subscore.Contracts.Contract, foreign_key: :contract_id
    belongs_to :created_by, Subscore.Accounts.User, foreign_key: :created_by_user_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :co_number,
    :title,
    :description,
    :reason,
    :status,
    :amount,
    :markup_percent,
    :days_added,
    :impact_analysis,
    :approved_by,
    :approved_at,
    :project_id,
    :contract_id,
    :created_by_user_id
  ]

  @update_fields @create_fields -- [:project_id, :created_by_user_id]

  @doc "Changeset for creating a new change order. Requires title, project, and creator."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(change_order, attrs) do
    change_order
    |> cast(attrs, @create_fields)
    |> validate_required([:title, :project_id, :created_by_user_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:amount, greater_than_or_equal_to: 0)
    |> validate_number(:markup_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> foreign_key_constraint(:project_id)
    |> foreign_key_constraint(:contract_id)
    |> foreign_key_constraint(:created_by_user_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing change order. Cannot change project or creator."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(change_order, attrs) do
    change_order
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:amount, greater_than_or_equal_to: 0)
    |> validate_number(:markup_percent, greater_than_or_equal_to: 0, less_than: 100)
    |> foreign_key_constraint(:contract_id)
  end
end
