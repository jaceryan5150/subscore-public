defmodule Subscore.Repo.Migrations.AddSupabaseUserIdToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :supabase_user_id, :text
    end

    create unique_index(:users, [:supabase_user_id])
  end
end
