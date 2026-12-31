defmodule Subscore.Projects.ProjectMember do
  @moduledoc """
  A user's membership and role on a project.

  Enforces unique user-per-project via a composite constraint.
  Roles define field access and notification routing.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @roles ~w(member superintendent foreman project_manager safety_officer)

  schema "project_members" do
    field :role, :string, default: "member"

    belongs_to :project, Subscore.Projects.Project, foreign_key: :project_id
    belongs_to :user, Subscore.Accounts.User, foreign_key: :user_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @doc "Changeset for creating a new project membership. Requires project and user."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(project_member, attrs) do
    project_member
    |> cast(attrs, [:role, :project_id, :user_id])
    |> validate_required([:project_id, :user_id])
    |> validate_inclusion(:role, @roles)
    |> foreign_key_constraint(:project_id)
    |> foreign_key_constraint(:user_id)
    |> unique_constraint([:project_id, :user_id])
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating a member's role. Cannot change project or user."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(project_member, attrs) do
    project_member
    |> cast(attrs, [:role])
    |> validate_inclusion(:role, @roles)
  end
end
