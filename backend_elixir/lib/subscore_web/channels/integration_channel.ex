defmodule SubscoreWeb.IntegrationChannel do
  @moduledoc """
  Channel for real-time integration sync progress.

  Clients join "integration:{connection_id}" to receive sync lifecycle
  events: sync_started, sync_completed, sync_failed, and batch_received
  signals. Authorization checks that the connection belongs to the user's
  organization.
  """
  use Phoenix.Channel

  alias Subscore.Integrations
  alias Subscore.Kernel.EventBus

  @impl true
  def join("integration:" <> connection_id, _params, socket) do
    org_id = socket.assigns.organization_id

    case Integrations.get_connection(org_id, connection_id) do
      nil ->
        {:error, %{reason: "not_found"}}

      connection ->
        # Subscribe to this org's integration events
        EventBus.subscribe(EventBus.org_topic(org_id, "integration"))

        {:ok,
         %{
           connection_id: connection.id,
           provider: connection.provider,
           status: connection.status
         }, assign(socket, :connection_id, connection_id)}
    end
  end

  @impl true
  def handle_info(%{type: event_type, entity_id: entity_id} = event, socket)
      when entity_id == socket.assigns.connection_id do
    push(socket, to_string(event_type), Map.drop(event, [:type]))
    {:noreply, socket}
  end

  # Batch received events don't have entity_id matching connection_id,
  # but they're relevant to anyone watching this connection's integration feed.
  def handle_info(%{type: "integration.batch_received"} = event, socket) do
    push(socket, "integration.batch_received", Map.drop(event, [:type]))
    {:noreply, socket}
  end

  # Ignore events for other connections
  def handle_info(_event, socket) do
    {:noreply, socket}
  end
end
