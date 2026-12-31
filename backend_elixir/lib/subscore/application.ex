defmodule Subscore.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      SubscoreWeb.Telemetry,
      Subscore.Repo,
      {DNSCluster, query: Application.get_env(:subscore, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Subscore.PubSub},
      # AIOS Kernel — shared infrastructure services (EventBus, AuditLogger)
      Subscore.Kernel.Supervisor,
      # Intelligence — behavioral signal buffer (ETS + batch DB writes)
      Subscore.Intelligence.SignalCollector,
      # Contract analysis pipeline — DynamicSupervisor for analysis orchestrators
      Subscore.Contracts.PipelineSupervisor,
      # Intelligence surface — per-org desk management
      {Registry, keys: :unique, name: Subscore.Intelligence.DeskRegistry},
      Subscore.Intelligence.DeskSupervisor,
      # Intelligence surface — periodic insight generation
      Subscore.Intelligence.InsightEngine,
      # Intelligence surface — domain event routing to DeskServer
      {Subscore.Intelligence.DeskEventHandler, org_ids: []},
      # Substrate document processing pipeline
      Subscore.Substrate.PipelineSupervisor,
      # Integrations — per-connection sync workers
      {Registry, keys: :unique, name: Subscore.Integrations.SyncRegistry},
      Subscore.Integrations.SyncSupervisor,
      # Resume active integration connections after supervisor is ready
      {Task,
       fn ->
         Subscore.Integrations.list_active_connection_pairs()
         |> Enum.each(fn {id, org_id} ->
           Subscore.Integrations.SyncSupervisor.ensure_started(id, org_id)
         end)
       end},
      # Start to serve requests, typically the last entry
      SubscoreWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Subscore.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    SubscoreWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
