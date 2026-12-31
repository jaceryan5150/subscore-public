defmodule Subscore.Repo.Migrations.AddBidDueDateToEstimates do
  use Ecto.Migration

  def change do
    alter table(:estimates) do
      add :bid_due_date, :date
    end

    create index(:estimates, [:organization_id, :bid_due_date],
             where: "status = 'in_progress' AND bid_due_date IS NOT NULL"
           )
  end
end
