defmodule Subscore.Storage do
  @moduledoc """
  Storage behaviour and dispatcher.

  Delegates to the configured adapter: `Storage.Local` (dev/test) or
  `Storage.S3` (prod — Tigris on Fly.io). Adapter is set via:

      config :subscore, Subscore.Storage, adapter: Subscore.Storage.Local

  All adapters implement the same four-function contract. File keys are
  opaque strings of the form `"{org_id}/{uuid}.{ext}"`.
  """

  @type file_key :: String.t()

  @callback upload(org_id :: String.t(), filename :: String.t(), content :: binary()) ::
              {:ok, file_key()} | {:error, term()}
  @callback download(file_key()) :: {:ok, binary()} | {:error, term()}
  @callback delete(file_key()) :: :ok | {:error, term()}
  @callback exists?(file_key()) :: boolean()

  @doc "Store a file upload. Returns `{:ok, file_key}`."
  @spec upload(String.t(), String.t(), binary()) :: {:ok, file_key()} | {:error, term()}
  def upload(org_id, filename, content), do: adapter().upload(org_id, filename, content)

  @doc "Download a file by key. Returns `{:ok, binary}`."
  @spec download(file_key()) :: {:ok, binary()} | {:error, term()}
  def download(file_key), do: adapter().download(file_key)

  @doc "Delete a file by key."
  @spec delete(file_key()) :: :ok | {:error, term()}
  def delete(file_key), do: adapter().delete(file_key)

  @doc "Check if a file exists."
  @spec exists?(file_key()) :: boolean()
  def exists?(file_key), do: adapter().exists?(file_key)

  @doc """
  Download file to a temporary local path for tools that need filesystem access
  (e.g. PDF parsers). Caller is responsible for cleanup via `File.rm/1`.
  """
  @spec download_to_temp(file_key()) :: {:ok, Path.t()} | {:error, term()}
  def download_to_temp(file_key) do
    with {:ok, content} <- download(file_key) do
      ext = Path.extname(file_key)
      tmp = Path.join(System.tmp_dir!(), "subscore_#{:erlang.unique_integer([:positive])}#{ext}")
      File.write!(tmp, content)
      {:ok, tmp}
    end
  end

  defp adapter do
    Application.get_env(:subscore, __MODULE__, [])
    |> Keyword.get(:adapter, Subscore.Storage.Local)
  end
end
