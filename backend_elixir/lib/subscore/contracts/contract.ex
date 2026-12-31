defmodule Subscore.Contracts.Contract do
  @moduledoc """
  An uploaded contract document awaiting or having completed analysis.

  Tracks the source file metadata and current processing status.
  Each contract belongs to an organization (multi-tenant root) and
  the user who uploaded it.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(draft not_started in_progress completed failed)

  @create_fields [
    :title,
    :gc_name,
    :project_name,
    :status,
    :source_file_url,
    :file_type,
    :file_size_bytes,
    :organization_id,
    :uploaded_by_user_id,
    :project_id
  ]

  @update_fields @create_fields -- [:organization_id, :uploaded_by_user_id]

  schema "contracts" do
    # Identity
    field :title, :string
    field :gc_name, :string
    field :project_name, :string
    field :status, :string, default: "not_started"

    # File metadata
    field :source_file_url, :string
    field :file_type, :string
    field :file_size_bytes, :integer

    # Associations
    belongs_to :project, Subscore.Projects.Project
    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id
    belongs_to :uploaded_by, Subscore.Accounts.User, foreign_key: :uploaded_by_user_id
    has_many :analyses, Subscore.Contracts.Analysis

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @doc "Changeset for creating a new contract. Requires title, file info, org, and uploader."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(contract, attrs) do
    contract
    |> cast(attrs, @create_fields)
    |> validate_required([
      :title,
      :source_file_url,
      :file_type,
      :file_size_bytes,
      :organization_id,
      :uploaded_by_user_id
    ])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:file_size_bytes, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:uploaded_by_user_id)
    |> foreign_key_constraint(:project_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing contract. Cannot change org or uploader."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(contract, attrs) do
    contract
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:file_size_bytes, greater_than_or_equal_to: 0)
  end
end
