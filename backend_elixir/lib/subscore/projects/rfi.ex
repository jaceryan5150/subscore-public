defmodule Subscore.Projects.Rfi do
  @moduledoc """
  A Request for Information on a construction project.

  RFIs are formal questions sent to the architect or engineer when
  drawings or specs are unclear. They are auto-numbered per project
  (e.g. RFI-001) and carry priority and lifecycle status.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(open answered closed)
  @priorities ~w(low normal high urgent)

  schema "rfis" do
    field :rfi_number, :string
    field :subject, :string
    field :question, :string
    field :answer, :string
    field :status, :string, default: "open"
    field :priority, :string, default: "normal"
    field :assigned_to, :string
    field :responded_by, :string
    field :date_sent, :naive_datetime
    field :date_required, :naive_datetime
    field :date_answered, :naive_datetime
    field :suggested_response, :string

    belongs_to :project, Subscore.Projects.Project, foreign_key: :project_id
    belongs_to :created_by, Subscore.Accounts.User, foreign_key: :created_by_user_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :rfi_number,
    :subject,
    :question,
    :answer,
    :status,
    :priority,
    :assigned_to,
    :responded_by,
    :date_sent,
    :date_required,
    :date_answered,
    :suggested_response,
    :project_id,
    :created_by_user_id
  ]

  @update_fields @create_fields -- [:project_id, :created_by_user_id]

  @doc "Changeset for creating a new RFI. Requires subject, question, project, and creator."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(rfi, attrs) do
    rfi
    |> cast(attrs, @create_fields)
    |> validate_required([:subject, :question, :project_id, :created_by_user_id])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:priority, @priorities)
    |> foreign_key_constraint(:project_id)
    |> foreign_key_constraint(:created_by_user_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing RFI. Cannot change project or creator."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(rfi, attrs) do
    rfi
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:priority, @priorities)
  end
end
