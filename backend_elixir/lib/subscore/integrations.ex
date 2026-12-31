defmodule Subscore.Integrations do
  @moduledoc """
  The Integrations bounded context.

  Manages integration connections, OAuth tokens, and sync states
  for external data sources. All queries are scoped by organization_id
  for multi-tenant isolation.
  """

  import Ecto.Query

  alias Subscore.Repo
  alias Subscore.Integrations.{IntegrationConnection, OAuthToken, SyncState}

  # --- Integration Connections ---

  @doc "List all integration connections for an organization."
  @spec list_connections(String.t()) :: [IntegrationConnection.t()]
  def list_connections(org_id) do
    IntegrationConnection
    |> where(organization_id: ^org_id)
    |> where([c], c.status != "revoked")
    |> order_by([c], desc: c.inserted_at)
    |> preload(:oauth_token)
    |> Repo.all()
  end

  @doc "Get a specific connection by ID, scoped to organization."
  @spec get_connection(String.t(), String.t()) :: IntegrationConnection.t() | nil
  def get_connection(org_id, connection_id) do
    IntegrationConnection
    |> where(id: ^connection_id, organization_id: ^org_id)
    |> preload([:oauth_token, :sync_states])
    |> Repo.one()
  end

  @doc "List all active connection {id, org_id} pairs — used to resume sync workers on restart."
  @spec list_active_connection_pairs() :: [{String.t(), String.t()}]
  def list_active_connection_pairs do
    IntegrationConnection
    |> where(status: "active")
    |> select([c], {c.id, c.organization_id})
    |> Repo.all()
  end

  @doc "Get an active connection by ID (any org — used for webhook processing)."
  @spec get_active_connection(String.t()) ::
          {:ok, IntegrationConnection.t()} | {:error, :not_found}
  def get_active_connection(connection_id) do
    IntegrationConnection
    |> where(id: ^connection_id, status: "active")
    |> preload(:oauth_token)
    |> Repo.one()
    |> case do
      nil -> {:error, :not_found}
      connection -> {:ok, connection}
    end
  end

  @doc "Create a new integration connection."
  @spec create_connection(map()) ::
          {:ok, IntegrationConnection.t()} | {:error, Ecto.Changeset.t()}
  def create_connection(attrs) do
    %IntegrationConnection{}
    |> IntegrationConnection.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Update an existing integration connection."
  @spec update_connection(IntegrationConnection.t(), map()) ::
          {:ok, IntegrationConnection.t()} | {:error, Ecto.Changeset.t()}
  def update_connection(%IntegrationConnection{} = connection, attrs) do
    connection
    |> IntegrationConnection.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Disconnect an integration — revoke status, delete tokens and sync states."
  @spec disconnect(IntegrationConnection.t()) ::
          {:ok, IntegrationConnection.t()} | {:error, Ecto.Changeset.t()}
  def disconnect(%IntegrationConnection{} = connection) do
    Ecto.Multi.new()
    |> Ecto.Multi.delete_all(
      :tokens,
      from(t in OAuthToken, where: t.connection_id == ^connection.id)
    )
    |> Ecto.Multi.delete_all(
      :sync_states,
      from(s in SyncState, where: s.connection_id == ^connection.id)
    )
    |> Ecto.Multi.update(
      :connection,
      IntegrationConnection.update_changeset(connection, %{status: "revoked"})
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{connection: connection}} -> {:ok, connection}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  # --- OAuth Tokens ---

  @doc "Create or update OAuth tokens for a connection."
  @spec upsert_oauth_token(map()) :: {:ok, OAuthToken.t()} | {:error, Ecto.Changeset.t()}
  def upsert_oauth_token(attrs) do
    %OAuthToken{}
    |> OAuthToken.create_changeset(attrs)
    |> Repo.insert(
      on_conflict:
        {:replace,
         [
           :access_token_encrypted,
           :refresh_token_encrypted,
           :token_type,
           :expires_at,
           :scopes,
           :updated_at
         ]},
      conflict_target: :connection_id,
      returning: true
    )
  end

  @doc "Update an existing OAuth token (used during refresh)."
  @spec update_oauth_token(OAuthToken.t(), map()) ::
          {:ok, OAuthToken.t()} | {:error, Ecto.Changeset.t()}
  def update_oauth_token(%OAuthToken{} = token, attrs) do
    token
    |> OAuthToken.update_changeset(attrs)
    |> Repo.update()
  end

  # --- Sync States ---

  @doc "List sync states for a connection."
  @spec list_sync_states(String.t()) :: [SyncState.t()]
  def list_sync_states(connection_id) do
    SyncState
    |> where(connection_id: ^connection_id)
    |> order_by(:resource_type)
    |> Repo.all()
  end

  @doc "Get or create a sync state for a connection and resource type."
  @spec get_or_create_sync_state(String.t(), String.t()) ::
          {:ok, SyncState.t()} | {:error, Ecto.Changeset.t()}
  def get_or_create_sync_state(connection_id, resource_type) do
    %SyncState{}
    |> SyncState.create_changeset(%{
      connection_id: connection_id,
      resource_type: resource_type
    })
    |> Repo.insert(
      on_conflict: :nothing,
      conflict_target: [:connection_id, :resource_type]
    )
    |> case do
      {:ok, _} ->
        # Always fetch from DB: on_conflict: :nothing returns the in-memory struct
        # (with a freshly generated UUID) when a conflict fires — not the existing row.
        # Fetching ensures we always get the canonical DB record.
        {:ok, Repo.get_by!(SyncState, connection_id: connection_id, resource_type: resource_type)}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  @doc "Update sync state after a sync cycle (cursor, status, timestamps)."
  @spec update_sync_state(SyncState.t(), map()) ::
          {:ok, SyncState.t()} | {:error, Ecto.Changeset.t()}
  def update_sync_state(%SyncState{} = sync_state, attrs) do
    sync_state
    |> SyncState.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Mark sync state as syncing (in progress)."
  @spec mark_syncing(SyncState.t()) :: {:ok, SyncState.t()} | {:error, Ecto.Changeset.t()}
  def mark_syncing(%SyncState{} = sync_state) do
    update_sync_state(sync_state, %{status: "syncing"})
  end

  @doc "Mark sync state as completed with updated cursor."
  @spec mark_sync_completed(SyncState.t(), map()) ::
          {:ok, SyncState.t()} | {:error, Ecto.Changeset.t()}
  def mark_sync_completed(%SyncState{} = sync_state, cursor) do
    update_sync_state(sync_state, %{
      status: "idle",
      sync_cursor: cursor,
      last_sync_at: DateTime.utc_now(),
      sync_count: (sync_state.sync_count || 0) + 1,
      error_info: nil
    })
  end

  @doc "Mark sync state as failed with error info."
  @spec mark_sync_failed(SyncState.t(), term()) ::
          {:ok, SyncState.t()} | {:error, Ecto.Changeset.t()}
  def mark_sync_failed(%SyncState{} = sync_state, error) do
    update_sync_state(sync_state, %{
      status: "error",
      error_info: %{
        "error" => sanitize_error(error),
        "failed_at" => DateTime.to_iso8601(DateTime.utc_now())
      }
    })
  end

  defp sanitize_error(error) when is_binary(error), do: String.slice(error, 0, 500)
  defp sanitize_error(error), do: String.slice(inspect(error), 0, 500)

  # --- Signals (SubstrateEvent queries for integration events) ---

  alias Subscore.Substrate.SubstrateEvent

  @doc """
  List integration signals for a connection, paginated.

  Queries SubstrateEvents where the connection is the entity_id
  (sync lifecycle events) OR where the event type matches the
  connection's provider prefix. Supports filtering by type prefix
  and since timestamp.

  Options:
    - `:page` — page number (default 1)
    - `:per_page` — results per page (default 50, max 100)
    - `:type` — filter by event type prefix (e.g., "integration.qb")
    - `:since` — only events after this ISO8601 datetime
  """
  @spec list_signals(String.t(), String.t(), keyword()) :: %{
          signals: [SubstrateEvent.t()],
          total: integer(),
          page: integer(),
          per_page: integer()
        }
  def list_signals(org_id, connection_id, opts \\ []) do
    page = max(Keyword.get(opts, :page, 1), 1)
    per_page = min(Keyword.get(opts, :per_page, 50), 100)
    type_filter = Keyword.get(opts, :type)
    since = Keyword.get(opts, :since)

    base_query =
      from(e in SubstrateEvent,
        where: e.organization_id == ^org_id,
        where: like(e.type, "integration.%"),
        where:
          e.entity_id == ^connection_id or
            e.correlation_id == ^connection_id,
        order_by: [desc: e.created_at]
      )

    query = apply_signal_filters(base_query, type_filter, since)

    total = Repo.aggregate(query, :count)

    signals =
      query
      |> limit(^per_page)
      |> offset(^((page - 1) * per_page))
      |> Repo.all()

    %{signals: signals, total: total, page: page, per_page: per_page}
  end

  defp apply_signal_filters(query, nil, nil), do: query

  defp apply_signal_filters(query, type_prefix, nil) when is_binary(type_prefix) do
    pattern = type_prefix <> "%"
    from(e in query, where: like(e.type, ^pattern))
  end

  defp apply_signal_filters(query, nil, since) when is_binary(since) do
    case NaiveDateTime.from_iso8601(since) do
      {:ok, dt} -> from(e in query, where: e.created_at >= ^dt)
      _ -> query
    end
  end

  defp apply_signal_filters(query, type_prefix, since) do
    query
    |> apply_signal_filters(type_prefix, nil)
    |> apply_signal_filters(nil, since)
  end
end
