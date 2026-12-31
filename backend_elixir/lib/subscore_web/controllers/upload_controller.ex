defmodule SubscoreWeb.UploadController do
  use SubscoreWeb, :controller

  require Logger

  alias Subscore.Contracts
  alias Subscore.Storage

  # 50 MB
  @max_file_size 50 * 1024 * 1024
  @allowed_types ["application/pdf"]

  @doc """
  POST /api/contracts/upload

  Accepts multipart PDF upload. Stores file via Local storage,
  creates Contract record, returns 201 with contract JSON.
  """
  def upload(conn, params) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    with {:ok, upload} <- fetch_upload(params),
         :ok <- validate_file(upload),
         {:ok, file_key} <- store_file(org_id, upload),
         {:ok, contract} <- create_contract(org_id, user_id, upload, file_key, params) do
      conn
      |> put_status(:created)
      |> json(%{contract: contract_json(contract)})
    else
      {:error, :missing_file} ->
        conn |> put_status(:bad_request) |> json(%{error: "No file provided"})

      {:error, :invalid_type} ->
        conn |> put_status(:unprocessable_entity) |> json(%{error: "Only PDF files are accepted"})

      {:error, :file_too_large} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "File too large (max 50 MB)"})

      {:error, reason} ->
        Logger.warning("Contract upload failed: #{inspect(reason)}")
        conn |> put_status(:unprocessable_entity) |> json(%{error: "Upload processing failed"})
    end
  end

  defp fetch_upload(%{"file" => %Plug.Upload{} = upload}), do: {:ok, upload}
  defp fetch_upload(_params), do: {:error, :missing_file}

  defp validate_file(%Plug.Upload{content_type: ct}) when ct in @allowed_types, do: :ok
  defp validate_file(%Plug.Upload{}), do: {:error, :invalid_type}

  defp store_file(org_id, %Plug.Upload{path: tmp_path, filename: filename}) do
    case File.read(tmp_path) do
      {:ok, content} when byte_size(content) <= @max_file_size ->
        Storage.upload(org_id, filename, content)
        |> case do
          {:ok, file_key} -> {:ok, file_key}
          {:error, _} = err -> err
        end

      {:ok, _content} ->
        {:error, :file_too_large}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp create_contract(
         org_id,
         user_id,
         %Plug.Upload{filename: filename, content_type: ct, path: tmp_path},
         file_key,
         params
       ) do
    size =
      case File.stat(tmp_path) do
        {:ok, %{size: s}} -> s
        _ -> 0
      end

    # Use frontend-provided title if present, otherwise derive from filename
    title =
      case Map.get(params, "title", "") |> String.trim() do
        "" -> Path.rootname(filename) |> String.replace(~r/[-_]/, " ") |> String.trim()
        t -> t
      end

    title = if title == "", do: "Uploaded Contract", else: title

    attrs = %{
      organization_id: org_id,
      uploaded_by_user_id: user_id,
      title: title,
      source_file_url: file_key,
      file_type: ct,
      file_size_bytes: size
    }

    # Optional fields from frontend
    attrs = if gc = Map.get(params, "gcName"), do: Map.put(attrs, :gc_name, gc), else: attrs

    attrs =
      if pn = Map.get(params, "projectName"),
        do: Map.put(attrs, :project_name, pn),
        else: attrs

    Contracts.create_contract(attrs)
  end

  defp contract_json(contract) do
    %{
      id: contract.id,
      title: contract.title,
      status: contract.status,
      fileType: contract.file_type,
      fileSizeBytes: contract.file_size_bytes,
      sourceFileUrl: contract.source_file_url,
      organizationId: contract.organization_id,
      createdAt: contract.created_at
    }
  end
end
