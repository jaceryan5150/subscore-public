defmodule SubscoreWeb.SubstrateChannel do
  @moduledoc """
  Phoenix Channel for real-time substrate pipeline progress.
  Clients join `substrate:pipeline:{correlation_id}` to receive
  phase progress events for a specific pipeline run.
  """

  use SubscoreWeb, :channel

  alias Subscore.Kernel.EventBus

  @impl true
  def join("substrate:pipeline:" <> correlation_id, _params, socket) do
    org_id = socket.assigns.organization_id

    # Subscribe to org's substrate events
    EventBus.subscribe(EventBus.org_topic(org_id, "substrate"))

    socket = assign(socket, :correlation_id, correlation_id)

    {:ok, %{correlation_id: correlation_id}, socket}
  end

  @impl true
  def handle_info(%{type: event_type, correlation_id: cid, data: data}, socket) do
    if cid == socket.assigns.correlation_id do
      push(socket, event_type, data)
    end

    {:noreply, socket}
  end

  # Catch-all for other messages
  def handle_info(_msg, socket), do: {:noreply, socket}
end
