defmodule Subscore.Integrations.Google.Gmail do
  @moduledoc """
  Gmail sync module using the History API for incremental email syncing.

  Full sync fetches the latest message list and stores the historyId as cursor.
  Incremental sync uses history.list to get changes since the stored historyId.
  """

  require Logger

  alias Subscore.Integrations.OAuthManager

  @base_url "https://gmail.googleapis.com/gmail/v1/users/me"
  @max_results 100

  @doc "Full sync — fetches recent messages and establishes historyId cursor."
  @spec full_sync(map()) :: {:ok, [map()], map()} | {:error, term()}
  def full_sync(connection) do
    with {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         {:ok, profile} <- get_profile(token),
         {:ok, messages} <- list_messages(token, @max_results) do
      signals = Enum.map(messages, &message_to_signal/1)
      cursor = %{"history_id" => to_string(profile["historyId"])}
      {:ok, signals, cursor}
    end
  end

  @doc "Incremental sync — fetches changes since the stored historyId."
  @spec incremental_sync(map(), map()) :: {:ok, [map()], map()} | {:error, term()}
  def incremental_sync(connection, sync_state) do
    history_id = get_in(sync_state.sync_cursor, ["history_id"])

    with {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         {:ok, %{"history" => history, "historyId" => new_history_id}} <-
           list_history(token, history_id) do
      signals =
        history
        |> Enum.flat_map(fn h -> Map.get(h, "messagesAdded", []) end)
        |> Enum.map(fn %{"message" => msg} -> message_to_signal(msg) end)

      cursor = %{"history_id" => to_string(new_history_id)}
      {:ok, signals, cursor}
    else
      # 404 means historyId is too old — fall back to full sync
      {:error, {:api_error, 404, _}} -> full_sync(connection)
      error -> error
    end
  end

  defp get_profile(token) do
    api_get("#{@base_url}/profile", token)
  end

  defp list_messages(token, max_results) do
    case api_get("#{@base_url}/messages?maxResults=#{max_results}", token) do
      {:ok, %{"messages" => messages}} -> {:ok, messages}
      {:ok, %{}} -> {:ok, []}
      error -> error
    end
  end

  defp list_history(token, history_id) do
    url = "#{@base_url}/history?startHistoryId=#{history_id}&historyTypes=messageAdded"
    api_get(url, token)
  end

  defp message_to_signal(message) do
    %{
      type: "integration.email.received",
      source: "sync",
      entity_type: "email",
      entity_id: message["id"],
      data: %{
        thread_id: message["threadId"],
        label_ids: message["labelIds"] || []
      },
      occurred_at: DateTime.utc_now()
    }
  end

  defp api_get(url, token) do
    case Req.get(url, headers: [{"authorization", "Bearer #{token}"}]) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status, body: body}} -> {:error, {:api_error, status, body}}
      {:error, reason} -> {:error, {:request_failed, reason}}
    end
  end
end
