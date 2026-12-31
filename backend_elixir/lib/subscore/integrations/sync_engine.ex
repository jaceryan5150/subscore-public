defmodule Subscore.Integrations.SyncEngine do
  @moduledoc """
  Per-connection GenServer that manages scheduled sync cycles.

  Uses Process.send_after for scheduling with exponential backoff
  and jitter on errors. Each active integration connection gets its
  own SyncEngine process, registered via Registry for named lookup.
  """
  use GenServer

  require Logger

  alias Subscore.Integrations
  alias Subscore.Integrations.{Connector, OAuthManager}
  alias Subscore.Kernel.EventBus

  @default_interval :timer.minutes(5)
  @max_backoff :timer.minutes(30)
  @base_backoff :timer.seconds(30)
  # After this many consecutive errors, mark the connection as broken and stop.
  @circuit_breaker_threshold 20

  # --- Client API ---

  @doc "Start a SyncEngine for the given connection."
  @spec start_link({String.t(), String.t()}) :: GenServer.on_start()
  def start_link({connection_id, org_id}) do
    GenServer.start_link(__MODULE__, {connection_id, org_id}, name: via_tuple(connection_id))
  end

  @doc "Trigger an immediate sync for a connection."
  @spec trigger_sync(String.t()) :: :ok
  def trigger_sync(connection_id) do
    GenServer.cast(via_tuple(connection_id), :sync_now)
  end

  @doc "Get the current sync status for a connection."
  @spec get_status(String.t()) :: {:ok, map()} | {:error, :not_running}
  def get_status(connection_id) do
    case Registry.lookup(Subscore.Integrations.SyncRegistry, connection_id) do
      [{pid, _}] -> {:ok, GenServer.call(pid, :get_status)}
      [] -> {:error, :not_running}
    end
  end

  # --- Server Callbacks ---

  @impl true
  def init({connection_id, org_id}) do
    state = %{
      connection_id: connection_id,
      org_id: org_id,
      consecutive_errors: 0,
      sync_interval: @default_interval,
      last_sync_result: nil
    }

    # Random initial delay (spread across the full sync interval) prevents
    # thundering herd when many connections restart at once.
    schedule_sync(state, :rand.uniform(@default_interval))

    Logger.info("SyncEngine started for connection #{connection_id}")
    {:ok, state}
  end

  @impl true
  def handle_info(:sync, state) do
    case do_sync(state) do
      :ok ->
        new_state = %{
          state
          | consecutive_errors: 0,
            sync_interval: @default_interval,
            last_sync_result: :ok
        }

        schedule_sync(new_state)
        {:noreply, new_state}

      {:error, :connection_revoked} ->
        Logger.info(
          "SyncEngine #{state.connection_id}: connection revoked or not found, stopping"
        )

        {:stop, :normal, state}

      {:error, reason} ->
        errors = state.consecutive_errors + 1

        Logger.warning(
          "SyncEngine #{state.connection_id}: sync failed (attempt #{errors}): #{inspect(reason)}"
        )

        if errors >= @circuit_breaker_threshold do
          Logger.error(
            "SyncEngine #{state.connection_id}: circuit breaker tripped after #{errors} errors, stopping"
          )

          case Integrations.get_connection(state.org_id, state.connection_id) do
            nil -> :ok
            connection -> Integrations.update_connection(connection, %{status: "error"})
          end

          {:stop, :normal, state}
        else
          backoff = calculate_backoff(errors)

          new_state = %{
            state
            | consecutive_errors: errors,
              sync_interval: backoff,
              last_sync_result: {:error, reason}
          }

          schedule_sync(new_state)
          {:noreply, new_state}
        end
    end
  end

  @impl true
  def handle_cast(:sync_now, state) do
    send(self(), :sync)
    {:noreply, state}
  end

  @impl true
  def handle_call(:get_status, _from, state) do
    status = %{
      connection_id: state.connection_id,
      consecutive_errors: state.consecutive_errors,
      sync_interval_ms: state.sync_interval,
      last_sync_result: state.last_sync_result
    }

    {:reply, status, state}
  end

  # --- Private Helpers ---

  defp via_tuple(connection_id) do
    {:via, Registry, {Subscore.Integrations.SyncRegistry, connection_id}}
  end

  defp schedule_sync(state, delay \\ nil) do
    Process.send_after(self(), :sync, delay || state.sync_interval)
  end

  defp calculate_backoff(consecutive_errors) do
    base = @base_backoff * trunc(:math.pow(2, min(consecutive_errors, 10)))
    jitter = :rand.uniform(max(div(base, 4), 1))
    min(base + jitter, @max_backoff)
  end

  defp do_sync(state) do
    with {:connection, {:ok, connection}} <-
           {:connection, Integrations.get_active_connection(state.connection_id)},
         {:ok, _access_token} <- OAuthManager.get_valid_access_token(connection),
         {:ok, connector} <- Connector.connector_for(connection.provider) do
      # Emit sync started event
      EventBus.persist_and_broadcast(state.org_id, "integration", %{
        type: "integration.sync_started",
        source: "system",
        entity_type: "integration_connection",
        entity_id: state.connection_id,
        data: %{provider: connection.provider}
      })

      # Sync each resource type
      results =
        connector.resource_types()
        |> Enum.map(fn resource_type ->
          sync_resource(connection, connector, resource_type)
        end)

      # Update last_synced_at
      Integrations.update_connection(connection, %{last_synced_at: DateTime.utc_now()})

      # Emit sync completed event
      EventBus.persist_and_broadcast(state.org_id, "integration", %{
        type: "integration.sync_completed",
        source: "system",
        entity_type: "integration_connection",
        entity_id: state.connection_id,
        data: %{
          provider: connection.provider,
          resource_results:
            Enum.map(results, fn {rt, status} -> %{resource_type: rt, status: status} end)
        }
      })

      if Enum.all?(results, fn {_rt, status} -> status == :ok end) do
        :ok
      else
        {:error, :partial_sync_failure}
      end
    else
      {:connection, {:error, :not_found}} -> {:error, :connection_revoked}
      {:error, reason} -> {:error, reason}
    end
  end

  defp sync_resource(connection, connector, resource_type) do
    with {:ok, sync_state} <- Integrations.get_or_create_sync_state(connection.id, resource_type),
         {:ok, _} <- Integrations.mark_syncing(sync_state) do
      result =
        if sync_state.sync_cursor == %{} or sync_state.sync_cursor == nil do
          connector.full_sync(connection, resource_type)
        else
          connector.incremental_sync(connection, sync_state)
        end

      case result do
        {:ok, signals, cursor} ->
          # Batch persist all signals in one DB round-trip, then broadcast once
          EventBus.persist_and_broadcast_batch(connection.organization_id, "integration", signals)
          Integrations.mark_sync_completed(sync_state, cursor)
          {resource_type, :ok}

        {:error, reason} ->
          Integrations.mark_sync_failed(sync_state, reason)
          {resource_type, :error}
      end
    else
      {:error, reason} ->
        Logger.warning("Failed to prepare sync for #{resource_type}: #{inspect(reason)}")
        {resource_type, :error}
    end
  end
end
