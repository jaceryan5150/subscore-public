defmodule Subscore.Substrate.DrawingSheet do
  @moduledoc """
  A single sheet extracted from an uploaded drawing set PDF.

  Tracks title block metadata: sheet number, revision, discipline,
  and issue status. Discipline is inferred from the sheet number prefix
  (E=Electrical, A=Architectural, S=Structural, M=Mechanical, P=Plumbing).
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @disciplines ~w(architectural structural mechanical electrical plumbing civil landscape fire_protection other)
  @issue_statuses ~w(for_construction for_review preliminary as_built record other)

  @create_fields [
    :sheet_number,
    :revision,
    :discipline,
    :title,
    :issue_status,
    :page_number,
    :project_id,
    :document_id,
    :organization_id
  ]

  @update_fields @create_fields -- [:project_id, :organization_id]

  schema "drawing_index" do
    field :sheet_number, :string
    field :revision, :string
    field :discipline, :string
    field :title, :string
    field :issue_status, :string
    field :page_number, :integer

    belongs_to :project, Subscore.Projects.Project, foreign_key: :project_id
    belongs_to :document, Subscore.Projects.ProjectDocument, foreign_key: :document_id
    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @doc "Changeset for creating a new drawing sheet entry. Requires sheet number, project, and org."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(drawing_sheet, attrs) do
    drawing_sheet
    |> cast(attrs, @create_fields)
    |> validate_required([:sheet_number, :project_id, :organization_id])
    |> validate_inclusion(:discipline, @disciplines)
    |> validate_inclusion(:issue_status, @issue_statuses)
    |> validate_number(:page_number, greater_than: 0)
    |> foreign_key_constraint(:project_id)
    |> foreign_key_constraint(:document_id)
    |> foreign_key_constraint(:organization_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating a drawing sheet. Cannot change project or org."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(drawing_sheet, attrs) do
    drawing_sheet
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:discipline, @disciplines)
    |> validate_inclusion(:issue_status, @issue_statuses)
    |> validate_number(:page_number, greater_than: 0)
  end
end
