defmodule Subscore.Integrations.Google.Drive do
  @moduledoc """
  Google Drive sync using the Changes API for incremental file tracking.

  Full sync fetches the start page token and recent files.
  Incremental sync uses the stored page token to get only changes.
  Filters by mimeType to focus on construction-relevant documents.
  """

  require Logger

  alias Subscore.Integrations.OAuthManager

  @base_url "https://www.googleapis.com/drive/v3"
  @page_size 100

  # Construction-relevant MIME types
  @relevant_mime_types [
    "application/pdf",
    "image/jpeg",
    "image/png",
    "application/vnd.google-apps.spreadsheet",
    "application/vnd.google-apps.document",
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
  ]

  @doc "Full sync — fetches recent files and stores the changes start page token."
  @spec full_sync(map()) :: {:ok, [map()], map()} | {:error, term()}
  def full_sync(connection) do
    with {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         {:ok, start_page_token} <- get_start_page_token(token),
         {:ok, files} <- list_recent_files(token) do
      signals = files |> Enum.filter(&relevant_file?/1) |> Enum.map(&file_to_signal/1)
      cursor = %{"page_token" => start_page_token}
      {:ok, signals, cursor}
    end
  end

  @doc "Incremental sync — fetches changes since the stored page token."
  @spec incremental_sync(map(), map()) :: {:ok, [map()], map()} | {:error, term()}
  def incremental_sync(connection, sync_state) do
    page_token = get_in(sync_state.sync_cursor, ["page_token"])

    with {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         {:ok, changes, new_page_token} <- list_changes(token, page_token) do
      signals =
        changes
        |> Enum.filter(fn c -> c["file"] && relevant_file?(c["file"]) end)
        |> Enum.map(fn c -> change_to_signal(c) end)

      cursor = %{"page_token" => new_page_token}
      {:ok, signals, cursor}
    end
  end

  defp get_start_page_token(token) do
    case api_get("#{@base_url}/changes/startPageToken", token) do
      {:ok, %{"startPageToken" => page_token}} -> {:ok, page_token}
      error -> error
    end
  end

  defp list_recent_files(token) do
    params =
      URI.encode_query(%{
        pageSize: @page_size,
        fields: "files(id,name,mimeType,modifiedTime,size,webViewLink,parents)",
        orderBy: "modifiedTime desc"
      })

    case api_get("#{@base_url}/files?#{params}", token) do
      {:ok, %{"files" => files}} -> {:ok, files}
      {:ok, %{}} -> {:ok, []}
      error -> error
    end
  end

  defp list_changes(token, page_token, acc \\ []) do
    params =
      URI.encode_query(%{
        pageToken: page_token,
        pageSize: @page_size,
        fields:
          "nextPageToken,newStartPageToken,changes(file(id,name,mimeType,modifiedTime,size,webViewLink,parents),removed,fileId)"
      })

    case api_get("#{@base_url}/changes?#{params}", token) do
      {:ok, %{"changes" => changes, "nextPageToken" => next_page}} ->
        list_changes(token, next_page, acc ++ (changes || []))

      {:ok, %{"changes" => changes, "newStartPageToken" => new_start_token}} ->
        {:ok, acc ++ (changes || []), new_start_token}

      {:ok, %{"newStartPageToken" => new_start_token}} ->
        {:ok, acc, new_start_token}

      error ->
        error
    end
  end

  defp relevant_file?(%{"mimeType" => mime_type}) do
    mime_type in @relevant_mime_types
  end

  defp relevant_file?(_), do: false

  defp file_to_signal(file) do
    %{
      type: "integration.drive.file_modified",
      source: "sync",
      entity_type: "drive_file",
      entity_id: file["id"],
      data: %{
        name: file["name"],
        mime_type: file["mimeType"],
        modified_time: file["modifiedTime"],
        size: file["size"],
        web_view_link: file["webViewLink"],
        parents: file["parents"] || []
      },
      occurred_at: parse_datetime(file["modifiedTime"]) || DateTime.utc_now()
    }
  end

  defp change_to_signal(%{"removed" => true, "fileId" => file_id}) do
    %{
      type: "integration.drive.file_removed",
      source: "sync",
      entity_type: "drive_file",
      entity_id: file_id,
      data: %{removed: true},
      occurred_at: DateTime.utc_now()
    }
  end

  defp change_to_signal(%{"file" => file}) do
    file_to_signal(file)
  end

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
