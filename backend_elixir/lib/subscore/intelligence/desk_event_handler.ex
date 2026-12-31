defmodule Subscore.Intelligence.DeskEventHandler do
  @moduledoc """
  Subscribes to org-level domain events and routes them to DeskServer.

  Listens on `org:{org_id}:analysis`, `org:{org_id}:substrate`, and
  `org:{org_id}:integration` topics for events that should produce desk
  items (high-risk analysis complete, revision conflicts detected,
  integration sync failures, deadline approaching).

  This GenServer is a singleton — one process handles event routing for all
  subscribed organizations. New organizations are subscribed dynamically via
  `subscribe_org/1`.
  """
  use GenServer

  require Logger

  alias Subscore.Kernel.EventBus
  alias Subscore.Intelligence.DeskServer

  @topics ~w(analysis substrate integration)

  # --- Client API ---

  @doc "Start the DeskEventHandler linked to the calling process."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "Subscribe to events for a new organization."
  @spec subscribe_org(String.t()) :: :ok
  def subscribe_org(org_id) do
    GenServer.cast(__MODULE__, {:subscribe, org_id})
  end

  @doc "Return the set of currently subscribed organization IDs."
  @spec subscribed_orgs() :: MapSet.t(String.t())
  def subscribed_orgs do
    GenServer.call(__MODULE__, :subscribed_orgs)
  end

  # --- Server Callbacks ---

  @impl true
  def init(opts) do
    org_ids = Keyword.get(opts, :org_ids, [])

    for org_id <- org_ids, topic <- @topics do
      EventBus.subscribe(EventBus.org_topic(org_id, topic))
    end

    {:ok, %{subscribed_orgs: MapSet.new(org_ids)}}
  end

  @impl true
  def handle_call(:subscribed_orgs, _from, state) do
    {:reply, state.subscribed_orgs, state}
  end

  @impl true
  def handle_cast({:subscribe, org_id}, state) do
    if MapSet.member?(state.subscribed_orgs, org_id) do
      {:noreply, state}
    else
      for topic <- @topics do
        EventBus.subscribe(EventBus.org_topic(org_id, topic))
      end

      Logger.info("DeskEventHandler: subscribed to events for org #{org_id}")
      {:noreply, %{state | subscribed_orgs: MapSet.put(state.subscribed_orgs, org_id)}}
    end
  end

  # Handle analysis completion events routed via PubSub.
  # EventBus.broadcast enriches events with :timestamp and :event_id.
  # We translate the event shape to match what DeskServer.process_event expects:
  #   %{type: :analysis_complete, risk_score: score, title: ..., description: ..., source_id: ...}
  @impl true
  def handle_info(%{type: :analysis_complete} = event, state) do
    case extract_org_id(event) do
      nil ->
        Logger.warning("DeskEventHandler: analysis_complete event missing organization_id")

      org_id ->
        translated = translate_analysis_event(event)
        DeskServer.handle_event(org_id, translated)
    end

    {:noreply, state}
  end

  # Handle integration sync completion with partial failures.
  # Creates a desk item when one or more resource types fail to sync.
  @impl true
  def handle_info(
        %{type: "integration.sync_completed", data: %{resource_results: results}} = event,
        state
      ) do
    failed = Enum.filter(results, fn r -> Map.get(r, :status) == :error end)

    if failed != [] do
      case extract_org_id(event) do
        nil ->
          Logger.warning("DeskEventHandler: integration.sync_completed missing organization_id")

        org_id ->
          provider = get_in(event, [:data, :provider]) || "unknown"
          failed_types = Enum.map_join(failed, ", ", & &1.resource_type)

          DeskServer.handle_event(org_id, %{
            type: :integration_sync_failed,
            source_id: Map.get(event, :entity_id, Ecto.UUID.generate()),
            title: "Sync failed: #{provider}",
            description: "Resources failed to sync: #{failed_types}",
            metadata: %{
              provider: provider,
              failed_resource_types: Enum.map(failed, & &1.resource_type)
            }
          })
      end
    end

    {:noreply, state}
  end

  # Catch-all for other typed domain events (future expansion).
  @impl true
  def handle_info(%{type: _type}, state) do
    {:noreply, state}
  end

  # Catch-all for unexpected messages.
  @impl true
  def handle_info(_msg, state) do
    {:noreply, state}
  end

  # --- Private Helpers ---

  defp extract_org_id(%{organization_id: org_id}) when is_binary(org_id), do: org_id
  defp extract_org_id(%{payload: %{organization_id: org_id}}) when is_binary(org_id), do: org_id
  defp extract_org_id(_), do: nil

  defp translate_analysis_event(event) do
    payload = Map.get(event, :payload, %{})

    # Support both shapes:
    # 1. Flat: %{risk_score: 85, title: "...", ...} (from DeskServer tests)
    # 2. Nested: %{payload: %{overall_risk_score: 85, contract_title: "..."}} (from pipeline)
    risk_score = Map.get(payload, :overall_risk_score, Map.get(event, :risk_score, 0))
    contract_title = Map.get(payload, :contract_title, "Unknown")

    %{
      type: :analysis_complete,
      risk_score: risk_score,
      source_id: Map.get(event, :analysis_id, Map.get(event, :source_id, Ecto.UUID.generate())),
      title:
        Map.get(
          event,
          :title,
          "High-risk contract: #{contract_title}"
        ),
      description:
        Map.get(
          event,
          :description,
          "Analysis completed with risk score #{risk_score}/100"
        ),
      metadata: Map.get(event, :metadata, %{})
    }
  end
end
