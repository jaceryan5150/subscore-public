defmodule Subscore.Integrations.Google.Calendar do
  @moduledoc """
  Google Calendar sync using the Events API with syncToken for incremental updates.

  Full sync fetches all events from the primary calendar and stores the syncToken.
  Incremental sync uses the stored syncToken to get only changes.
  """

  require Logger

  alias Subscore.Integrations.OAuthManager

  @base_url "https://www.googleapis.com/calendar/v3"
  @max_results 250

  @doc "Full sync — fetches all events from primary calendar."
  @spec full_sync(map()) :: {:ok, [map()], map()} | {:error, term()}
  def full_sync(connection) do
    with {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         {:ok, events, sync_token} <- fetch_events(token, nil) do
      signals = Enum.map(events, &event_to_signal/1)
      cursor = %{"sync_token" => sync_token}
      {:ok, signals, cursor}
    end
  end

  @doc "Incremental sync — fetches changes since last syncToken."
  @spec incremental_sync(map(), map()) :: {:ok, [map()], map()} | {:error, term()}
  def incremental_sync(connection, sync_state) do
    sync_token = get_in(sync_state.sync_cursor, ["sync_token"])

    with {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         {:ok, events, new_sync_token} <- fetch_events(token, sync_token) do
      signals = Enum.map(events, &event_to_signal/1)
      cursor = %{"sync_token" => new_sync_token}
      {:ok, signals, cursor}
    else
      # 410 Gone means syncToken expired — fall back to full sync
      {:error, {:api_error, 410, _}} -> full_sync(connection)
      error -> error
    end
  end

  defp fetch_events(token, sync_token, page_token \\ nil, acc \\ []) do
    params = build_params(sync_token, page_token)
    url = "#{@base_url}/calendars/primary/events?#{URI.encode_query(params)}"

    case api_get(url, token) do
      {:ok, %{"items" => items, "nextPageToken" => next_page}} ->
        fetch_events(token, sync_token, next_page, acc ++ (items || []))

      {:ok, %{"items" => items, "nextSyncToken" => next_sync_token}} ->
        {:ok, acc ++ (items || []), next_sync_token}

      {:ok, %{"nextSyncToken" => next_sync_token}} ->
        {:ok, acc, next_sync_token}

      error ->
        error
    end
  end

  defp build_params(nil, nil),
    do: %{maxResults: @max_results, singleEvents: true, orderBy: "startTime"}

  defp build_params(nil, page_token),
    do: %{
      maxResults: @max_results,
      singleEvents: true,
      orderBy: "startTime",
      pageToken: page_token
    }

  defp build_params(sync_token, nil), do: %{syncToken: sync_token}
  defp build_params(sync_token, page_token), do: %{syncToken: sync_token, pageToken: page_token}

  defp event_to_signal(event) do
    %{
      type: event_type(event),
      source: "sync",
      entity_type: "calendar_event",
      entity_id: event["id"],
      data: %{
        summary: event["summary"],
        start: get_in(event, ["start", "dateTime"]) || get_in(event, ["start", "date"]),
        end: get_in(event, ["end", "dateTime"]) || get_in(event, ["end", "date"]),
        status: event["status"],
        organizer: get_in(event, ["organizer", "email"]),
        attendees: Enum.map(event["attendees"] || [], & &1["email"])
      },
      occurred_at: parse_datetime(event["updated"]) || DateTime.utc_now()
    }
  end

  defp event_type(%{"status" => "cancelled"}), do: "integration.calendar.event_cancelled"
  defp event_type(_), do: "integration.calendar.event_updated"

  defp parse_datetime(nil), do: nil

  defp parse_datetime(str) do
    case DateTime.from_iso8601(str) do
      {:ok, dt, _} -> dt
      _ -> nil
    end
  end

  defp api_get(url, token) do
    case Req.get(url, headers: [{"authorization", "Bearer #{token}"}]) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status, body: body}} -> {:error, {:api_error, status, body}}
      {:error, reason} -> {:error, {:request_failed, reason}}
    end
  end
end
