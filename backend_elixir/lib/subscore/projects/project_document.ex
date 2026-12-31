defmodule Subscore.Projects.ProjectDocument do
  @moduledoc """
  A file uploaded to a project.

  Tracks file metadata (name, URL, type, size) and categorization.
  Documents feed into the substrate pipeline for classification and
  entity extraction.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @categories ~w(general contract drawing specification submittal rfi photo safety)

  schema "project_documents" do
    field :file_name, :string
    field :file_url, :string
    field :file_type, :string
    field :file_size_bytes, :integer
    field :category, :string, default: "general"
    field :description, :string

    belongs_to :project, Subscore.Projects.Project, foreign_key: :project_id
    belongs_to :uploaded_by, Subscore.Accounts.User, foreign_key: :uploaded_by_user_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :file_name,
    :file_url,
    :file_type,
    :file_size_bytes,
    :category,
    :description,
    :project_id,
    :uploaded_by_user_id
  ]

  @update_fields [:category, :description]

  @doc "Changeset for creating a new project document. Requires file info, project, and uploader."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(project_document, attrs) do
    project_document
    |> cast(attrs, @create_fields)
    |> validate_required([:file_name, :file_url, :file_type, :project_id, :uploaded_by_user_id])
    |> validate_inclusion(:category, @categories)
    |> validate_number(:file_size_bytes, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:project_id)
    |> foreign_key_constraint(:uploaded_by_user_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating a document's category or description."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(project_document, attrs) do
    project_document
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:category, @categories)
  end
end
