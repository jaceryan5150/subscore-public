defmodule Subscore.Integrations.Google.Connector do
  @moduledoc """
  Google Workspace connector — syncs Gmail, Calendar, and Drive.

  Implements the Connector behaviour as a facade that dispatches
  to resource-specific modules based on the resource_type being synced.
  """
  @behaviour Subscore.Integrations.Connector

  alias Subscore.Integrations.Google.{Gmail, Calendar, Drive}

  @impl true
  def provider_name, do: "google"

  @impl true
  def required_scopes do
    [
      "https://www.googleapis.com/auth/gmail.readonly",
      "https://www.googleapis.com/auth/calendar.readonly",
      "https://www.googleapis.com/auth/drive.metadata.readonly"
    ]
  end

  @impl true
  def resource_types, do: ["emails", "calendar_events", "drive_files"]

  @impl true
  def full_sync(connection, "emails"), do: Gmail.full_sync(connection)
  def full_sync(connection, "calendar_events"), do: Calendar.full_sync(connection)
  def full_sync(connection, "drive_files"), do: Drive.full_sync(connection)
  def full_sync(_connection, type), do: {:error, {:unknown_resource_type, type}}

  @impl true
  def incremental_sync(connection, %{resource_type: "emails"} = sync_state),
    do: Gmail.incremental_sync(connection, sync_state)

  def incremental_sync(connection, %{resource_type: "calendar_events"} = sync_state),
    do: Calendar.incremental_sync(connection, sync_state)

  def incremental_sync(connection, %{resource_type: "drive_files"} = sync_state),
    do: Drive.incremental_sync(connection, sync_state)

  def incremental_sync(_connection, sync_state),
    do: {:error, {:unknown_resource_type, sync_state.resource_type}}
end
