defmodule Subscore.Repo.Migrations.AddContractProjectFk do
  use Ecto.Migration

  def change do
    # The project_id column already exists as a plain string.
    # Add the foreign key constraint.
    alter table(:contracts) do
      modify :project_id, references(:projects, type: :string, on_delete: :nilify_all),
        from: :string
    end

    create_if_not_exists index(:contracts, [:project_id])
  end
end
