defmodule Subscore.Substrate.PipelineSupervisor do
  @moduledoc """
  DynamicSupervisor for substrate pipeline GenServer instances.
  Each document upload spawns one pipeline process.
  """
  use DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one, max_children: 10)
  end

  @doc "Start a pipeline process for a document."
  @spec start_pipeline(map()) :: {:ok, pid()} | {:error, term()}
  def start_pipeline(args) when is_map(args) do
    # :transient restart — crashed pipelines restart for checkpoint recovery,
    # but normal exits (completed pipelines) do not restart.
    child_spec =
      {Subscore.Substrate.Pipeline, args}
      |> Supervisor.child_spec(restart: :transient)

    DynamicSupervisor.start_child(__MODULE__, child_spec)
  end
end
