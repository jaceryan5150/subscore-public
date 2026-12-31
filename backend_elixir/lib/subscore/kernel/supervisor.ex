defmodule Subscore.Kernel.Supervisor do
  @moduledoc """
  AIOS Kernel — supervises shared infrastructure services.

  All domain agents depend on these services:
  - Event Bus (PubSub) — cross-domain event routing
  - Audit Logger — append-only decision trail (legal requirement)
  - LLM Gateway — centralized LLM access (Phase 1)
  - Memory Manager — context paging (Phase 1)
  """
  use Supervisor

  def start_link(init_arg) do
    Supervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    children = [
      # Audit Logger — append-only decision log
      Subscore.Kernel.AuditLogger,
      # LLM Gateway — centralized LLM access with caching and routing
      Subscore.Kernel.LLM.Gateway
    ]

    Supervisor.init(children, strategy: :one_for_one)
  end
end
