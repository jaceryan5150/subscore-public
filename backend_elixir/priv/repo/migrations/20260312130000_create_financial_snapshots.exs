defmodule Subscore.Repo.Migrations.CreateFinancialSnapshots do
  use Ecto.Migration

  def change do
    create table(:financial_snapshots, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :snapshot_date, :date, null: false
      add :metrics, :map, null: false, default: %{}
      add :period_type, :string, null: false, default: "daily"

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:financial_snapshots, [:organization_id, :snapshot_date, :period_type])
    create index(:financial_snapshots, [:organization_id, :snapshot_date])
  end
end
