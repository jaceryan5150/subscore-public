defmodule Subscore.Integrations.SyncState do
  @moduledoc """
  Tracks sync progress for a specific resource type within a connection.

  Each connection has one sync state per resource type (e.g., "emails",
  "events", "files"). The sync_cursor stores provider-specific pagination
  tokens (historyId, syncToken, pageToken) for incremental sync.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(idle syncing error)

  @create_fields [
    :connection_id,
    :resource_type,
    :sync_cursor,
    :status,
    :next_sync_at
  ]

  @update_fields [
    :sync_cursor,
    :last_sync_at,
    :next_sync_at,
    :status,
    :error_info,
    :sync_count
  ]

  schema "sync_states" do
    field :resource_type, :string
    field :sync_cursor, :map, default: %{}
    field :last_sync_at, :utc_datetime_usec
    field :next_sync_at, :utc_datetime_usec
    field :status, :string, default: "idle"
    field :error_info, :map
    field :sync_count, :integer, default: 0

    belongs_to :connection, Subscore.Integrations.IntegrationConnection,
      foreign_key: :connection_id

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for creating a sync state. Requires connection and resource type."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(sync_state, attrs) do
    sync_state
    |> cast(attrs, @create_fields)
    |> validate_required([:connection_id, :resource_type])
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:connection_id)
    |> unique_constraint([:connection_id, :resource_type])
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating sync progress after a sync cycle."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(sync_state, attrs) do
    sync_state
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
  end
end
