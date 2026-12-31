defmodule Subscore.Repo.Migrations.FixNumberColumnTypes do
  use Ecto.Migration

  def change do
    # co_number and rfi_number are generated as zero-padded strings ("001", "002")
    # by the context modules, but were defined as :integer in the original migration.
    # Change to :string to match the application layer.
    alter table(:change_orders) do
      modify :co_number, :string, null: false, from: {:integer, null: false}
    end

    alter table(:rfis) do
      modify :rfi_number, :string, null: false, from: {:integer, null: false}
    end
  end
end
