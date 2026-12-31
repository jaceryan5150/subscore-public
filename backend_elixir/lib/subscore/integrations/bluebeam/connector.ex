defmodule Subscore.Integrations.Bluebeam.Connector do
  @moduledoc """
  Bluebeam Studio connector — syncs sessions, markups, and documents.

  Implements the Connector behaviour for Bluebeam Studio REST API.
  Uses API key authentication (stored in connection.config["api_key"],
  encrypted via OAuthManager) rather than OAuth2.

  This is a poll-only connector — no webhook support.
  Session-based sync: enumerate sessions → enumerate markups per session.
  """
  @behaviour Subscore.Integrations.Connector

  require Logger

  @base_url "https://studioapi.bluebeam.com/publicapi/v1"

  @impl true
  def provider_name, do: "bluebeam"

  @impl true
  def required_scopes, do: ["studio.read"]

  @impl true
  def resource_types, do: ["sessions", "markups", "documents"]

  @impl true
  def full_sync(connection, "sessions"), do: sync_sessions(connection)
  def full_sync(connection, "markups"), do: sync_markups(connection)
  def full_sync(connection, "documents"), do: sync_documents(connection)
  def full_sync(_connection, type), do: {:error, {:unknown_resource_type, type}}

  @impl true
  def incremental_sync(connection, %{resource_type: "sessions"} = sync_state),
    do: sync_sessions(connection, sync_state)

  def incremental_sync(connection, %{resource_type: "markups"} = sync_state),
    do: sync_markups(connection, sync_state)

  def incremental_sync(connection, %{resource_type: "documents"} = sync_state),
    do: sync_documents(connection, sync_state)

  def incremental_sync(_connection, sync_state),
    do: {:error, {:unknown_resource_type, sync_state.resource_type}}

  # --- Sessions ---

  defp sync_sessions(connection, sync_state \\ nil) do
    with {:ok, api_key} <- get_api_key(connection),
         {:ok, sessions} <- list_sessions(api_key, since_filter(sync_state)) do
      signals = Enum.map(sessions, &session_to_signal/1)
      cursor = %{"last_sync_at" => DateTime.to_iso8601(DateTime.utc_now())}
      {:ok, signals, cursor}
    end
  end

  # --- Markups ---

  defp sync_markups(connection, sync_state \\ nil) do
    with {:ok, api_key} <- get_api_key(connection),
         {:ok, sessions} <- list_sessions(api_key, nil),
         {:ok, markups} <- fetch_all_markups(api_key, sessions, since_filter(sync_state)) do
      signals = Enum.map(markups, &markup_to_signal/1)
      cursor = %{"last_sync_at" => DateTime.to_iso8601(DateTime.utc_now())}
      {:ok, signals, cursor}
    end
  end

  # --- Documents ---

  defp sync_documents(connection, sync_state \\ nil) do
    with {:ok, api_key} <- get_api_key(connection),
         {:ok, sessions} <- list_sessions(api_key, nil),
         {:ok, documents} <- fetch_all_documents(api_key, sessions, since_filter(sync_state)) do
      signals = Enum.map(documents, &document_to_signal/1)
      cursor = %{"last_sync_at" => DateTime.to_iso8601(DateTime.utc_now())}
      {:ok, signals, cursor}
    end
  end

  # --- API Operations ---

  defp list_sessions(api_key, since) do
    url =
      if since, do: "#{@base_url}/sessions?modified_after=#{since}", else: "#{@base_url}/sessions"

    case api_get(url, api_key) do
      {:ok, %{"Sessions" => sessions}} -> {:ok, sessions}
      {:ok, body} when is_list(body) -> {:ok, body}
      {:ok, _} -> {:ok, []}
      error -> error
    end
  end

  defp fetch_all_markups(api_key, sessions, since) do
    markups =
      sessions
      |> Enum.flat_map(fn session ->
        session_id = session["Id"] || session["id"]

        case list_session_markups(api_key, session_id, since) do
          {:ok, session_markups} ->
            Enum.map(session_markups, &Map.put(&1, "_session_id", session_id))

          {:error, reason} ->
            Logger.warning(
              "Failed to fetch markups for session #{session_id}: #{inspect(reason)}"
            )

            []
        end
      end)

    {:ok, markups}
  end

  defp list_session_markups(api_key, session_id, since) do
    url =
      if since,
        do: "#{@base_url}/sessions/#{session_id}/markups?modified_after=#{since}",
        else: "#{@base_url}/sessions/#{session_id}/markups"

    case api_get(url, api_key) do
      {:ok, %{"Markups" => markups}} -> {:ok, markups}
      {:ok, body} when is_list(body) -> {:ok, body}
      {:ok, _} -> {:ok, []}
      error -> error
    end
  end

  defp fetch_all_documents(api_key, sessions, since) do
    documents =
      sessions
      |> Enum.flat_map(fn session ->
        session_id = session["Id"] || session["id"]

        case list_session_documents(api_key, session_id, since) do
          {:ok, session_docs} ->
            Enum.map(session_docs, &Map.put(&1, "_session_id", session_id))

          {:error, reason} ->
            Logger.warning("Failed to fetch docs for session #{session_id}: #{inspect(reason)}")
            []
        end
      end)

    {:ok, documents}
  end

  defp list_session_documents(api_key, session_id, since) do
    url =
      if since,
        do: "#{@base_url}/sessions/#{session_id}/documents?modified_after=#{since}",
        else: "#{@base_url}/sessions/#{session_id}/documents"

    case api_get(url, api_key) do
      {:ok, %{"Documents" => docs}} -> {:ok, docs}
      {:ok, body} when is_list(body) -> {:ok, body}
      {:ok, _} -> {:ok, []}
      error -> error
    end
  end

  # --- Signal Builders ---

  defp session_to_signal(session) do
    %{
      type: "integration.bluebeam.session_synced",
      source: "sync",
      entity_type: "session",
      entity_id: to_string(session["Id"] || session["id"]),
      data: %{
        name: session["Name"] || session["name"],
        status: session["Status"] || session["status"],
        created: session["Created"] || session["created"],
        notification: session["Notification"] || session["notification"],
        restricted: session["Restricted"] || session["restricted"]
      },
      occurred_at:
        parse_datetime(session["Modified"] || session["modified"]) || DateTime.utc_now()
    }
  end

  defp markup_to_signal(markup) do
    %{
      type: markup_signal_type(markup),
      source: "sync",
      entity_type: "markup",
      entity_id: to_string(markup["Id"] || markup["id"]),
      data: %{
        session_id: markup["_session_id"],
        subject: markup["Subject"] || markup["subject"],
        label: markup["Label"] || markup["label"],
        status: markup["Status"] || markup["status"],
        author: markup["Author"] || markup["author"],
        page: markup["Page"] || markup["page"],
        comment: markup["Comments"] || markup["comments"],
        markup_type: markup["Type"] || markup["type"]
      },
      occurred_at: parse_datetime(markup["Modified"] || markup["modified"]) || DateTime.utc_now()
    }
  end

  defp document_to_signal(document) do
    %{
      type: "integration.bluebeam.document_synced",
      source: "sync",
      entity_type: "document",
      entity_id: to_string(document["Id"] || document["id"]),
      data: %{
        session_id: document["_session_id"],
        name: document["Name"] || document["name"],
        page_count: document["PageCount"] || document["pageCount"],
        version: document["Version"] || document["version"]
      },
      occurred_at:
        parse_datetime(document["Modified"] || document["modified"]) || DateTime.utc_now()
    }
  end

  # Map markup types to construction-relevant signal types
  defp markup_signal_type(markup) do
    case String.downcase(to_string(markup["Subject"] || markup["subject"] || "")) do
      "rfi" <> _ -> "integration.bluebeam.rfi_markup"
      "punch" <> _ -> "integration.bluebeam.punch_markup"
      _ -> "integration.bluebeam.markup_synced"
    end
  end

  # --- Helpers ---

  defp get_api_key(connection) do
    case get_in(connection.config, ["api_key"]) || connection.config[:api_key] do
      nil -> {:error, :no_api_key}
      key -> {:ok, key}
    end
  end

  defp since_filter(nil), do: nil

  defp since_filter(%{sync_cursor: %{"last_sync_at" => last}}), do: last

  defp since_filter(_), do: nil

  defp parse_datetime(nil), do: nil

  defp parse_datetime(str) when is_binary(str) do
    case DateTime.from_iso8601(str) do
      {:ok, dt, _} -> dt
      _ -> parse_naive_datetime(str)
    end
  end

  defp parse_datetime(_), do: nil

  defp parse_naive_datetime(str) do
    case NaiveDateTime.from_iso8601(str) do
      {:ok, ndt} -> DateTime.from_naive!(ndt, "Etc/UTC")
      _ -> nil
    end
  end

  defp api_get(url, api_key) do
    headers = [
      {"authorization", "Bearer #{api_key}"},
      {"accept", "application/json"}
    ]

    case Req.get(url, headers: headers) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status, body: body}} -> {:error, {:api_error, status, body}}
      {:error, reason} -> {:error, {:request_failed, reason}}
    end
  end
end
