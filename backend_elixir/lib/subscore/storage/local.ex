defmodule Subscore.Storage.Local do
  @moduledoc """
  Local file storage for development and testing.

  Stores files at `priv/uploads/{org_id}/{uuid}.{ext}`.
  Production uses `Subscore.Storage.S3` (Tigris).
  """

  @behaviour Subscore.Storage

  @upload_dir "priv/uploads"

  @impl true
  def upload(org_id, filename, content) when is_binary(content) do
    ext = Path.extname(filename)
    uuid = Ecto.UUID.generate()
    file_key = "#{org_id}/#{uuid}#{ext}"
    full_path = path(file_key)

    with :ok <- full_path |> Path.dirname() |> File.mkdir_p(),
         :ok <- File.write(full_path, content) do
      {:ok, file_key}
    end
  end

  @impl true
  def download(file_key) do
    File.read(path(file_key))
  end

  @impl true
  def delete(file_key) do
    File.rm(path(file_key))
  end

  @impl true
  def exists?(file_key) do
    File.exists?(path(file_key))
  end

  @doc "Get the absolute filesystem path for a file key. Local adapter only."
  def path(file_key) do
    Path.join([Application.app_dir(:subscore), @upload_dir, file_key])
  end
end
