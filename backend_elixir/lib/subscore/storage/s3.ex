defmodule Subscore.Storage.S3 do
  @moduledoc """
  S3-compatible storage adapter for Tigris (Fly.io).

  Stores files at `{bucket}/{org_id}/{uuid}.{ext}`. Configured via:

      config :subscore, Subscore.Storage.S3, bucket: "subscore-uploads"

      config :ex_aws,
        access_key_id: "...",
        secret_access_key: "...",
        region: "auto",
        s3: [scheme: "https://", host: "fly.storage.tigris.dev"]
  """

  @behaviour Subscore.Storage

  @impl true
  @spec upload(String.t(), String.t(), binary()) :: {:ok, String.t()} | {:error, term()}
  def upload(org_id, filename, content) when is_binary(content) do
    ext = Path.extname(filename)
    uuid = Ecto.UUID.generate()
    file_key = "#{org_id}/#{uuid}#{ext}"

    bucket()
    |> ExAws.S3.put_object(file_key, content, content_type: content_type(ext))
    |> ExAws.request()
    |> case do
      {:ok, _} -> {:ok, file_key}
      {:error, reason} -> {:error, {:s3_upload_failed, reason}}
    end
  end

  @impl true
  @spec download(String.t()) :: {:ok, binary()} | {:error, term()}
  def download(file_key) do
    bucket()
    |> ExAws.S3.get_object(file_key)
    |> ExAws.request()
    |> case do
      {:ok, %{body: body}} -> {:ok, body}
      {:error, reason} -> {:error, {:s3_download_failed, reason}}
    end
  end

  @impl true
  @spec delete(String.t()) :: :ok | {:error, term()}
  def delete(file_key) do
    bucket()
    |> ExAws.S3.delete_object(file_key)
    |> ExAws.request()
    |> case do
      {:ok, _} -> :ok
      {:error, reason} -> {:error, {:s3_delete_failed, reason}}
    end
  end

  @impl true
  @spec exists?(String.t()) :: boolean()
  def exists?(file_key) do
    bucket()
    |> ExAws.S3.head_object(file_key)
    |> ExAws.request()
    |> case do
      {:ok, _} -> true
      {:error, _} -> false
    end
  end

  defp bucket do
    Application.get_env(:subscore, __MODULE__, [])
    |> Keyword.fetch!(:bucket)
  end

  defp content_type(".pdf"), do: "application/pdf"

  defp content_type(".docx"),
    do: "application/vnd.openxmlformats-officedocument.wordprocessingml.document"

  defp content_type(".png"), do: "image/png"
  defp content_type(".jpg"), do: "image/jpeg"
  defp content_type(".jpeg"), do: "image/jpeg"
  defp content_type(_), do: "application/octet-stream"
end
