defmodule Subscore.Contracts.PipelineSupervisor do
  @moduledoc """
  DynamicSupervisor for spawning contract analysis orchestrator processes.

  Each contract analysis runs as a temporary GenServer under this supervisor.
  Processes terminate after completion (success or failure). Named under the
  Contracts bounded context to clarify scope and make room for additional
  supervisors (Intelligence, Substrate) in the supervision tree.
  """
  use DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  @doc "Start a new analysis orchestrator process."
  def start_analysis(analysis_id, contract_id, organization_id, user_id) do
    spec = {
      Subscore.Agents.Orchestrator,
      %{
        analysis_id: analysis_id,
        contract_id: contract_id,
        organization_id: organization_id,
        user_id: user_id
      }
    }

    DynamicSupervisor.start_child(__MODULE__, spec)
  end
end
