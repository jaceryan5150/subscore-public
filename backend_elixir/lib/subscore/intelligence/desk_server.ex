defmodule Subscore.Intelligence.DeskServer do
  @moduledoc """
  Per-organization GenServer managing the intelligence desk cache.

  Each organization gets its own DeskServer registered via Registry.
  The server maintains an in-memory cache of active desk items ordered
  by urgency, refreshed from the database on init and on demand. Domain
  events (e.g., analysis completion with high risk) trigger automatic
  desk item creation.
  """
  use GenServer

  require Logger

  alias Subscore.Intelligence

  @risk_threshold 70
  @desk_limit 20

  # --- Client API ---

  @doc "Start a DeskServer for the given organization."
  @spec start_link(String.t()) :: GenServer.on_start()
  def start_link(org_id) do
    GenServer.start_link(__MODULE__, org_id, name: via_tuple(org_id))
  end

  @doc """
  Start a DeskServer for the given organization, or return the existing one.

  Idempotent — safe to call multiple times for the same org_id.
  """
  @spec start_for_org(String.t()) :: {:ok, pid()} | {:error, term()}
  def start_for_org(org_id) do
    case Registry.lookup(Subscore.Intelligence.DeskRegistry, org_id) do
      [{pid, _}] ->
        {:ok, pid}

      [] ->
        case Subscore.Intelligence.DeskSupervisor.start_child(org_id) do
          {:ok, pid} -> {:ok, pid}
          {:error, {:already_started, pid}} -> {:ok, pid}
          {:error, reason} -> {:error, reason}
        end
    end
  end

  @doc "Get the current desk state (items and total count) for an organization."
  @spec get_desk(String.t()) :: {:ok, %{items: [map()], total_count: non_neg_integer()}}
  def get_desk(org_id) do
    {:ok, _pid} = ensure_started(org_id)
    GenServer.call(via_tuple(org_id), :get_desk)
  end

  @doc "Dismiss a desk item by ID and refresh the cache."
  @spec dismiss(String.t(), String.t()) :: :ok | {:error, term()}
  def dismiss(org_id, item_id) do
    {:ok, _pid} = ensure_started(org_id)
    GenServer.call(via_tuple(org_id), {:dismiss, item_id})
  end

  @doc "Force a cache refresh from the database."
  @spec refresh(String.t()) :: :ok
  def refresh(org_id) do
    {:ok, _pid} = ensure_started(org_id)
    GenServer.cast(via_tuple(org_id), :refresh)
  end

  @doc "Process a domain event that may create a desk item."
  @spec handle_event(String.t(), map()) :: :ok
  def handle_event(org_id, event) do
    {:ok, _pid} = ensure_started(org_id)
    GenServer.cast(via_tuple(org_id), {:handle_event, event})
  end

  # --- Server Callbacks ---

  @impl true
  def init(org_id) do
    state = load_state(org_id)
    {:ok, state}
  end

  @impl true
  def handle_call(:get_desk, _from, state) do
    reply = %{items: state.items, total_count: state.total_count}
    {:reply, {:ok, reply}, state}
  end

  def handle_call({:dismiss, item_id}, _from, state) do
    case Intelligence.dismiss_desk_item(item_id) do
      {:ok, _item} ->
        new_state = load_state(state.org_id)
        {:reply, :ok, new_state}

      {:error, reason} ->
        {:reply, {:error, reason}, state}
    end
  end

  @impl true
  def handle_cast(:refresh, state) do
    new_state = load_state(state.org_id)
    {:noreply, new_state}
  end

  def handle_cast({:handle_event, event}, state) do
    new_state = process_event(event, state)
    {:noreply, new_state}
  end

  # --- Private Helpers ---

  defp via_tuple(org_id) do
    {:via, Registry, {Subscore.Intelligence.DeskRegistry, org_id}}
  end

  defp ensure_started(org_id) do
    start_for_org(org_id)
  end

  defp load_state(org_id) do
    items = Intelligence.list_desk_items(org_id, limit: @desk_limit)
    total_count = Intelligence.count_active_desk_items(org_id)

    %{
      org_id: org_id,
      items: items,
      total_count: total_count
    }
  end

  defp process_event(%{type: :analysis_complete, risk_score: score} = event, state)
       when score >= @risk_threshold do
    attrs = %{
      organization_id: state.org_id,
      title: Map.get(event, :title, "High-risk analysis detected"),
      description:
        Map.get(event, :description, "Analysis completed with risk score #{score}/100"),
      urgency_score: score / 1.0,
      item_type: "risk_alert",
      source_type: "analysis",
      source_id: Map.get(event, :source_id, Ecto.UUID.generate()),
      metadata: Map.get(event, :metadata, %{})
    }

    case Intelligence.create_desk_item(attrs) do
      {:ok, _item} ->
        load_state(state.org_id)

      {:error, _reason} ->
        state
    end
  end

  defp process_event(event, state) do
    Logger.debug("DeskServer: unhandled event type #{inspect(Map.get(event, :type))}")
    state
  end
end
