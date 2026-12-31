defmodule Subscore.Projects.Project do
  @moduledoc """
  A construction project — the top-level container for all field activity.

  Tracks project identity, location, key stakeholders (GC, owner, architect),
  financial amounts, and schedule dates. All sub-entities (members, logs,
  change orders, RFIs, documents) belong to a project.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(bidding awarded active complete on_hold cancelled)

  schema "projects" do
    # Identity
    field :name, :string
    field :description, :string
    field :status, :string, default: "bidding"
    field :project_number, :string

    # Location
    field :address, :string
    field :city, :string
    field :state, :string
    field :zip_code, :string

    # Stakeholders
    field :gc_name, :string
    field :owner_name, :string
    field :architect_name, :string

    # Financial
    field :contract_amount, :decimal
    field :current_amount, :decimal

    # Schedule
    field :start_date, :date
    field :estimated_end_date, :date
    field :actual_end_date, :date

    # Associations
    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id

    has_many :project_members, Subscore.Projects.ProjectMember
    has_many :project_documents, Subscore.Projects.ProjectDocument
    has_many :daily_logs, Subscore.Projects.DailyLog
    has_many :change_orders, Subscore.Projects.ChangeOrder
    has_many :rfis, Subscore.Projects.Rfi
    has_many :estimates, Subscore.Estimating.Estimate

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :name,
    :description,
    :status,
    :project_number,
    :address,
    :city,
    :state,
    :zip_code,
    :gc_name,
    :owner_name,
    :architect_name,
    :contract_amount,
    :current_amount,
    :start_date,
    :estimated_end_date,
    :actual_end_date,
    :organization_id
  ]

  @update_fields @create_fields -- [:organization_id]

  @doc "Changeset for creating a new project. Requires name and org."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(project, attrs) do
    project
    |> cast(attrs, @create_fields)
    |> validate_required([:name, :organization_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:contract_amount, greater_than_or_equal_to: 0)
    |> validate_number(:current_amount, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:organization_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing project. Cannot change org."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(project, attrs) do
    project
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:contract_amount, greater_than_or_equal_to: 0)
    |> validate_number(:current_amount, greater_than_or_equal_to: 0)
  end
end
