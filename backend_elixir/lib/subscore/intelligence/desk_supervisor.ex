defmodule Subscore.Intelligence.DeskSupervisor do
  @moduledoc """
  DynamicSupervisor for per-organization DeskServer processes.

  Each organization gets its own DeskServer GenServer that manages
  the desk item cache. Processes are started on demand when the first
  request arrives for an organization and remain alive for the session.
  """
  use DynamicSupervisor

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  @doc "Start a DeskServer child process for the given organization."
  @spec start_child(String.t()) :: DynamicSupervisor.on_start_child()
  def start_child(org_id) do
    spec = {Subscore.Intelligence.DeskServer, org_id}
    DynamicSupervisor.start_child(__MODULE__, spec)
  end
end
