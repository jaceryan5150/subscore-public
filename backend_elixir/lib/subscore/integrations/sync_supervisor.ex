defmodule Subscore.Integrations.SyncSupervisor do
  @moduledoc """
  DynamicSupervisor for per-connection SyncEngine processes.

  Each active integration connection gets its own SyncEngine GenServer
  that handles scheduled data sync. Processes are started on demand
  when a connection is activated and stopped when disconnected.
  """
  use DynamicSupervisor

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one, max_children: 100)
  end

  @doc "Start a SyncEngine child process for the given connection."
  @spec start_child(String.t(), String.t()) :: DynamicSupervisor.on_start_child()
  def start_child(connection_id, org_id) do
    spec = {Subscore.Integrations.SyncEngine, {connection_id, org_id}}
    DynamicSupervisor.start_child(__MODULE__, spec)
  end

  @doc "Stop a SyncEngine child process for the given connection."
  @spec stop_child(String.t()) :: :ok | {:error, :not_found}
  def stop_child(connection_id) do
    case Registry.lookup(Subscore.Integrations.SyncRegistry, connection_id) do
      [{pid, _}] ->
        DynamicSupervisor.terminate_child(__MODULE__, pid)

      [] ->
        {:error, :not_found}
    end
  end

  @doc "Start or return existing SyncEngine for a connection."
  @spec ensure_started(String.t(), String.t()) :: {:ok, pid()} | {:error, term()}
  def ensure_started(connection_id, org_id) do
    case Registry.lookup(Subscore.Integrations.SyncRegistry, connection_id) do
      [{pid, _}] ->
        {:ok, pid}

      [] ->
        case start_child(connection_id, org_id) do
          {:ok, pid} -> {:ok, pid}
          {:error, {:already_started, pid}} -> {:ok, pid}
          {:error, reason} -> {:error, reason}
        end
    end
  end
end
