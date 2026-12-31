defmodule Subscore.Kernel.AuditLogger do
  @moduledoc """
  Append-only audit logger for agent decisions.

  Construction E&O liability requires every agent decision to be traceable:
  - What data was the agent given
  - What reasoning was applied
  - What confidence level
  - Whether a human approved the recommendation

  Phase 0: Logs to Logger (structured JSON).
  Phase 1: Persists to audit_entries table.
  """
  use GenServer
  require Logger

  def start_link(_opts) do
    GenServer.start_link(__MODULE__, :ok, name: __MODULE__)
  end

  @doc "Log an agent decision"
  def log_decision(attrs) do
    GenServer.cast(__MODULE__, {:log_decision, attrs})
  end

  # --- GenServer Callbacks ---

  @impl true
  def init(:ok) do
    {:ok, %{count: 0}}
  end

  @impl true
  def handle_cast({:log_decision, attrs}, state) do
    entry =
      Map.merge(attrs, %{
        logged_at: DateTime.utc_now() |> DateTime.to_iso8601(),
        entry_id: Ecto.UUID.generate()
      })

    Logger.info("AUDIT: #{Jason.encode!(entry)}")

    {:noreply, %{state | count: state.count + 1}}
  end
end
