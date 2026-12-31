defmodule Subscore.Substrate.Document do
  @moduledoc """
  A universal document in the substrate layer.

  Every uploaded file — contract, drawing, spec, estimate, photo, RFI,
  submittal — is first a Document. Domain-specific tables (contracts,
  drawing_index) reference back to this via document_id. This is the
  primitive that makes cross-domain intelligence possible.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @document_types ~w(contract drawing spec estimate photo rfi submittal change_order daily_log unknown)
  @statuses ~w(uploaded classifying classified processing complete failed)

  schema "documents" do
    field :original_filename, :string
    field :file_type, :string
    field :file_size_bytes, :integer
    field :storage_key, :string

    field :document_type, :string, default: "unknown"
    field :classification_confidence, :float
    field :classified_at, :utc_datetime_usec

    field :status, :string, default: "uploaded"

    field :extracted_metadata, :map, default: %{}

    belongs_to :organization, Subscore.Accounts.Organization
    belongs_to :uploaded_by_user, Subscore.Accounts.User
    belongs_to :project, Subscore.Projects.Project

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for creating a new document from an upload."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(document, attrs) do
    document
    |> cast(attrs, [
      :organization_id,
      :uploaded_by_user_id,
      :project_id,
      :original_filename,
      :file_type,
      :file_size_bytes,
      :storage_key,
      :document_type,
      :classification_confidence,
      :classified_at,
      :status,
      :extracted_metadata
    ])
    |> validate_required([:organization_id, :original_filename, :storage_key])
    |> validate_inclusion(:document_type, @document_types)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:file_size_bytes, greater_than: 0)
    |> validate_number(:classification_confidence,
      greater_than_or_equal_to: 0.0,
      less_than_or_equal_to: 1.0
    )
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:uploaded_by_user_id)
    |> foreign_key_constraint(:project_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating classification results."
  @spec classify_changeset(t(), map()) :: Ecto.Changeset.t()
  def classify_changeset(document, attrs) do
    document
    |> cast(attrs, [
      :document_type,
      :classification_confidence,
      :classified_at,
      :project_id,
      :status
    ])
    |> validate_inclusion(:document_type, @document_types)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:classification_confidence,
      greater_than_or_equal_to: 0.0,
      less_than_or_equal_to: 1.0
    )
  end
end
