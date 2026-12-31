defmodule Subscore.Repo.Migrations.CreateIntegrationTables do
  use Ecto.Migration

  def change do
    # Integration connections — links an organization to an external provider
    create table(:integration_connections, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :provider, :string, null: false
      add :status, :string, null: false, default: "pending"
      add :scopes, {:array, :string}, default: []
      add :config, :map, default: %{}

      add :connected_by_user_id, references(:users, type: :string, on_delete: :nilify_all)

      add :last_synced_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create index(:integration_connections, [:organization_id, :provider])
    create index(:integration_connections, [:organization_id, :status])

    create unique_index(:integration_connections, [:organization_id, :provider],
             where: "status != 'revoked'",
             name: :integration_connections_active_provider
           )

    # OAuth tokens — encrypted access/refresh tokens for a connection
    create table(:oauth_tokens, primary_key: false) do
      add :id, :string, primary_key: true

      add :connection_id,
          references(:integration_connections, type: :string, on_delete: :delete_all),
          null: false

      add :access_token_encrypted, :binary, null: false
      add :refresh_token_encrypted, :binary
      add :token_type, :string, default: "Bearer"
      add :expires_at, :utc_datetime_usec
      add :scopes, {:array, :string}, default: []

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:oauth_tokens, [:connection_id])

    # Sync states — per-resource cursor and status for incremental sync
    create table(:sync_states, primary_key: false) do
      add :id, :string, primary_key: true

      add :connection_id,
          references(:integration_connections, type: :string, on_delete: :delete_all),
          null: false

      add :resource_type, :string, null: false
      add :sync_cursor, :map, default: %{}
      add :last_sync_at, :utc_datetime_usec
      add :next_sync_at, :utc_datetime_usec
      add :status, :string, null: false, default: "idle"
      add :error_info, :map
      add :sync_count, :integer, default: 0

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:sync_states, [:connection_id, :resource_type])
    create index(:sync_states, [:status])
    create index(:sync_states, [:next_sync_at])
  end
end
