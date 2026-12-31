defmodule SubscoreWeb.WorkspaceChannel do
  @moduledoc """
  Channel for real-time workspace updates.

  Clients join "workspace:{org_id}" to receive desk updates, classification
  progress, insight notifications, and other workspace-wide events. This
  replaces polling for the Desk & Cabinet UI.
  """
  use Phoenix.Channel

  alias Subscore.Kernel.EventBus

  @impl true
  def join("workspace:" <> org_id, _params, socket) do
    if socket.assigns.organization_id == org_id do
      # Subscribe to org-level workspace events
      EventBus.subscribe(EventBus.org_topic(org_id, "workspace"))
      {:ok, %{}, socket}
    else
      {:error, %{reason: "unauthorized"}}
    end
  end

  @impl true
  def handle_info(%{type: event_type} = event, socket) do
    push(socket, to_string(event_type), Map.drop(event, [:type]))
    {:noreply, socket}
  end
end
