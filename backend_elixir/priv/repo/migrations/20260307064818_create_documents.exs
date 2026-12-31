defmodule Subscore.Repo.Migrations.CreateDocuments do
  use Ecto.Migration

  def change do
    create table(:documents, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :uploaded_by_user_id, references(:users, type: :string, on_delete: :nilify_all)
      add :project_id, references(:projects, type: :string, on_delete: :nilify_all)

      # File metadata
      add :original_filename, :string, null: false
      add :file_type, :string
      add :file_size_bytes, :integer
      add :storage_key, :string, null: false

      # Classification
      add :document_type, :string, default: "unknown"
      add :classification_confidence, :float
      add :classified_at, :utc_datetime_usec

      # Processing status
      add :status, :string, default: "uploaded", null: false

      # Extracted metadata (JSONB for flexibility)
      add :extracted_metadata, :map, default: %{}

      timestamps(type: :utc_datetime_usec)
    end

    create index(:documents, [:organization_id])
    create index(:documents, [:project_id])
    create index(:documents, [:document_type])
    create index(:documents, [:status])
    create index(:documents, [:organization_id, :document_type])
  end
end
