defmodule Subscore.Repo.Migrations.CreateIntelligenceTables do
  use Ecto.Migration

  def change do
    # Desk items — what the user sees on their desk right now
    create table(:desk_items, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :user_id, references(:users, type: :string, on_delete: :delete_all)

      add :title, :string, null: false
      add :description, :text
      add :urgency_score, :float, null: false, default: 0.0
      add :item_type, :string, null: false
      add :source_type, :string, null: false
      add :source_id, :string, null: false
      add :project_id, references(:projects, type: :string, on_delete: :delete_all)

      add :status, :string, default: "active", null: false
      add :dismissed_at, :utc_datetime_usec
      add :expires_at, :utc_datetime_usec
      add :metadata, :map, default: %{}

      timestamps(type: :utc_datetime_usec)
    end

    create index(:desk_items, [:organization_id, :status])
    create index(:desk_items, [:organization_id, :urgency_score])
    create index(:desk_items, [:user_id, :status])
    create index(:desk_items, [:source_type, :source_id])

    # Proactive insights — pre-computed intelligence surfaced in conversation bar
    create table(:proactive_insights, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :insight_type, :string, null: false
      add :title, :string, null: false
      add :description, :text, null: false
      add :confidence, :float, null: false
      add :source_type, :string
      add :source_id, :string
      add :project_id, references(:projects, type: :string, on_delete: :delete_all)

      add :status, :string, default: "active", null: false
      add :surfaced_at, :utc_datetime_usec
      add :engaged_at, :utc_datetime_usec
      add :dismissed_at, :utc_datetime_usec
      add :metadata, :map, default: %{}

      timestamps(type: :utc_datetime_usec)
    end

    create index(:proactive_insights, [:organization_id, :status])
    create index(:proactive_insights, [:organization_id, :insight_type])

    # Behavioral signals — raw user interaction data collected from day one
    create table(:behavioral_signals, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :user_id, references(:users, type: :string, on_delete: :delete_all), null: false

      add :signal_type, :string, null: false
      add :entity_type, :string
      add :entity_id, :string
      add :value, :map, default: %{}

      timestamps(type: :utc_datetime_usec)
    end

    create index(:behavioral_signals, [:organization_id, :user_id])
    create index(:behavioral_signals, [:signal_type])
    create index(:behavioral_signals, [:inserted_at])

    # User preferences — computed from behavioral signals, drives desk personalization
    create table(:user_preferences, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :user_id, references(:users, type: :string, on_delete: :delete_all), null: false

      add :preference_key, :string, null: false
      add :preference_value, :map, default: %{}
      add :source, :string, default: "system", null: false
      add :confidence, :float

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:user_preferences, [:user_id, :preference_key])
    create index(:user_preferences, [:organization_id])
  end
end
