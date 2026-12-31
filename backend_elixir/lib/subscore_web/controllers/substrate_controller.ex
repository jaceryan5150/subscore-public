defmodule SubscoreWeb.SubstrateController do
  @moduledoc """
  REST controller for substrate resources: events, drawing sheets, conflicts, and documents.

  Events are scoped by the authenticated user's organization_id.
  Drawing sheets are project-scoped with org ownership verification
  to enforce multi-tenant isolation.
  Documents are org-scoped with optional project and type filtering.
  """
  use SubscoreWeb, :controller

  import SubscoreWeb.ErrorHelpers, only: [format_errors: 1]

  require Logger

  alias Subscore.Projects
  alias Subscore.Storage
  alias Subscore.Substrate
  alias Subscore.Substrate.{Classifier, PipelineSupervisor}

  @allowed_content_types ~w(
    application/pdf
    application/vnd.openxmlformats-officedocument.wordprocessingml.document
    image/jpeg
    image/png
    image/heic
    image/heif
    image/webp
  )

  @max_file_size 50 * 1024 * 1024

  @doc "List substrate events for the authenticated organization."
  @spec events(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def events(conn, params) do
    org_id = conn.assigns.organization_id
    limit = Map.get(params, "limit", "50") |> parse_integer(50)
    offset = Map.get(params, "offset", "0") |> parse_integer(0)
    type = Map.get(params, "type")
    entity_type = Map.get(params, "entity_type")

    events =
      Substrate.list_events(org_id,
        limit: limit,
        offset: offset,
        type: type,
        entity_type: entity_type
      )

    json(conn, %{
      events: Enum.map(events, &event_json/1),
      total: length(events)
    })
  end

  @doc "List drawing sheets for a project. Returns 404 if project not found or belongs to another org."
  @spec drawing_sheets(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def drawing_sheets(conn, %{"project_id" => project_id}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        sheets = Substrate.list_drawing_sheets(project_id, org_id)

        json(conn, %{
          drawing_sheets: Enum.map(sheets, &drawing_sheet_json/1),
          total: length(sheets)
        })

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Create a drawing sheet entry for a project. Returns 404 if project not found or wrong org."
  @spec upload_drawing(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def upload_drawing(conn, %{"project_id" => project_id, "drawing" => drawing_params}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        attrs =
          drawing_params
          |> Map.put("project_id", project_id)
          |> Map.put("organization_id", org_id)

        case Substrate.create_drawing_sheet(attrs) do
          {:ok, sheet} ->
            conn
            |> put_status(:created)
            |> json(%{drawing_sheet: drawing_sheet_json(sheet)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Batch index drawing sheets for a project. Returns created sheets with conflict analysis."
  @spec index_drawings(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index_drawings(conn, %{"project_id" => project_id, "drawings" => drawings_params}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        case Substrate.batch_create_drawing_sheets(project_id, org_id, drawings_params) do
          {:ok, sheets} ->
            # Run conflict detection on all sheets for this project
            all_sheets = Substrate.list_drawing_sheets(project_id, org_id)

            conflicts =
              Subscore.Substrate.ConflictDetector.detect(Enum.map(all_sheets, &Map.from_struct/1))

            conn
            |> put_status(:created)
            |> json(%{
              drawing_sheets: Enum.map(sheets, &drawing_sheet_json/1),
              total: length(sheets),
              conflicts: Enum.map(conflicts, &conflict_json/1)
            })

          {:error, _idx, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Detect revision conflicts in drawing sheets for a project."
  @spec conflicts(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def conflicts(conn, %{"project_id" => project_id}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        conflicting = Substrate.detect_conflicts(project_id, org_id)
        json(conn, %{conflicts: Enum.map(conflicting, &drawing_sheet_json/1)})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  # --- Document endpoints ---

  @doc """
  POST /api/substrate/documents/upload

  Accepts a multipart file upload (PDF or DOCX). Classifies the document by filename,
  creates a Document record, and starts the substrate pipeline asynchronously.
  Returns 202 Accepted immediately with the document ID and correlation ID.
  """
  @spec upload_document(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def upload_document(conn, params) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id
    project_id = Map.get(params, "project_id")
    correlation_id = Ecto.UUID.generate()

    with :ok <- verify_project_access(project_id, org_id),
         {:ok, upload} <- fetch_upload(params),
         :ok <- validate_content_type(upload),
         {:ok, content} <- read_file(upload),
         {:ok, file_key} <- Storage.upload(org_id, upload.filename, content),
         {:ok, doc_type, confidence} <- Classifier.classify_by_filename(upload.filename),
         {:ok, doc} <-
           Substrate.create_document(%{
             organization_id: org_id,
             uploaded_by_user_id: user_id,
             project_id: project_id,
             original_filename: upload.filename,
             file_type: upload.content_type,
             file_size_bytes: byte_size(content),
             storage_key: file_key,
             document_type: doc_type,
             classification_confidence: confidence,
             classified_at: DateTime.utc_now(),
             status: "classified"
           }) do
      # Pipeline is fire-and-forget — a start failure is logged but does not block the
      # 202 response. The document record already exists and can be reprocessed later.
      case PipelineSupervisor.start_pipeline(%{
             document_id: doc.id,
             organization_id: org_id,
             user_id: user_id,
             project_id: project_id,
             correlation_id: correlation_id
           }) do
        {:ok, _pid} ->
          :ok

        {:error, reason} ->
          Logger.warning(
            "Document upload: pipeline start failed for #{doc.id} — #{inspect(reason)}"
          )
      end

      conn
      |> put_status(:accepted)
      |> json(%{
        documentId: doc.id,
        correlationId: correlation_id,
        status: "processing",
        documentType: doc_type
      })
    else
      :error ->
        # project_id belongs to another org (or does not exist) — same 404 the
        # sibling drawing actions return, so a foreign project_id cannot be probed.
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})

      {:error, :missing_file} ->
        conn |> put_status(:bad_request) |> json(%{error: "No file provided"})

      {:error, :invalid_type} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Only PDF and DOCX files are accepted"})

      {:error, :file_too_large} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "File too large (max 50 MB)"})

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: format_errors(changeset)})

      {:error, reason} ->
        Logger.error("Document upload failed: #{inspect(reason)}")
        conn |> put_status(:internal_server_error) |> json(%{error: "Upload processing failed"})
    end
  end

  @doc """
  GET /api/substrate/documents

  List documents for the authenticated organization. Supports filtering by
  project_id and document_type, with limit/offset pagination.
  """
  @spec list_documents(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def list_documents(conn, params) do
    org_id = conn.assigns.organization_id

    limit = Map.get(params, "limit", "50") |> parse_integer(50)
    offset = Map.get(params, "offset", "0") |> parse_integer(0)
    project_id = Map.get(params, "project_id")
    document_type = Map.get(params, "document_type")

    opts = [
      limit: limit,
      offset: offset,
      project_id: project_id,
      document_type: document_type
    ]

    documents = Substrate.list_documents(org_id, opts)

    total =
      Substrate.count_documents(org_id, project_id: project_id, document_type: document_type)

    json(conn, %{
      documents: Enum.map(documents, &document_json/1),
      total: total
    })
  end

  @doc """
  GET /api/substrate/documents/:id

  Show a single document with its extracted entities and (for drawing documents)
  the associated drawing sheets. Returns 404 if not found or belongs to another org.
  """
  @spec show_document(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show_document(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Substrate.get_document(id) do
      %{organization_id: ^org_id} = doc ->
        entities = get_in(doc.extracted_metadata, ["entities"]) || []

        drawing_sheets = fetch_drawing_sheets(doc)

        json(conn, %{
          document: document_json(doc),
          entities: entities,
          drawingSheets: drawing_sheets
        })

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Document not found"})
    end
  end

  # --- Document helpers ---

  # Verify the caller's org owns the given project before a document is attached to
  # it. A nil project_id is an org-level document (no project) and is allowed. A
  # project in another org, or a missing project, returns :error -> 404, matching
  # the sibling actions (drawing_sheets/upload_drawing/index_drawings/conflicts),
  # which all pin ^org_id against Projects.get_project/1.
  defp verify_project_access(nil, _org_id), do: :ok

  defp verify_project_access(project_id, org_id) do
    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} -> :ok
      _ -> :error
    end
  end

  defp fetch_drawing_sheets(%{
         document_type: "drawing",
         project_id: project_id,
         organization_id: org_id
       })
       when not is_nil(project_id) do
    # doc.organization_id is already == the caller's org (verified in show_document),
    # so this returns only the caller-org's sheets even if project_id is foreign.
    Substrate.list_drawing_sheets(project_id, org_id) |> Enum.map(&drawing_sheet_json/1)
  end

  defp fetch_drawing_sheets(_doc), do: []

  # --- Upload helpers ---

  @spec fetch_upload(map()) :: {:ok, Plug.Upload.t()} | {:error, :missing_file}
  defp fetch_upload(%{"file" => %Plug.Upload{} = upload}), do: {:ok, upload}
  defp fetch_upload(_), do: {:error, :missing_file}

  @spec validate_content_type(Plug.Upload.t()) :: :ok | {:error, :invalid_type}
  defp validate_content_type(%Plug.Upload{content_type: ct})
       when ct in @allowed_content_types,
       do: :ok

  defp validate_content_type(%Plug.Upload{}), do: {:error, :invalid_type}

  @spec read_file(Plug.Upload.t()) ::
          {:ok, binary()} | {:error, :file_too_large} | {:error, term()}
  defp read_file(%Plug.Upload{path: tmp_path}) do
    case File.read(tmp_path) do
      {:ok, content} when byte_size(content) <= @max_file_size -> {:ok, content}
      {:ok, _content} -> {:error, :file_too_large}
      {:error, reason} -> {:error, reason}
    end
  end

  @spec parse_integer(String.t() | integer(), integer()) :: integer()
  defp parse_integer(value, _default) when is_integer(value), do: value

  defp parse_integer(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} -> n
      :error -> default
    end
  end

  # --- JSON serializers ---

  defp event_json(event) do
    %{
      id: event.id,
      type: event.type,
      source: event.source,
      entityType: event.entity_type,
      entityId: event.entity_id,
      actorId: event.actor_id,
      data: event.data,
      correlationId: event.correlation_id,
      organizationId: event.organization_id,
      createdAt: event.created_at
    }
  end

  defp drawing_sheet_json(sheet) do
    %{
      id: sheet.id,
      sheetNumber: sheet.sheet_number,
      revision: sheet.revision,
      discipline: sheet.discipline,
      title: sheet.title,
      issueStatus: sheet.issue_status,
      pageNumber: sheet.page_number,
      projectId: sheet.project_id,
      documentId: sheet.document_id,
      organizationId: sheet.organization_id,
      createdAt: sheet.created_at
    }
  end

  defp conflict_json(conflict) do
    base = %{type: Atom.to_string(conflict.type)}

    case conflict.type do
      :revision_mismatch ->
        Map.merge(base, %{sheetNumber: conflict.sheet_number, revisions: conflict.revisions})

      :missing_in_sequence ->
        Map.merge(base, %{discipline: conflict.discipline, missingSheets: conflict.missing_sheets})
    end
  end

  defp document_json(doc) do
    %{
      id: doc.id,
      originalFilename: doc.original_filename,
      fileType: doc.file_type,
      fileSizeBytes: doc.file_size_bytes,
      documentType: doc.document_type,
      classificationConfidence: doc.classification_confidence,
      status: doc.status,
      extractedMetadata: doc.extracted_metadata,
      projectId: doc.project_id,
      createdAt: doc.inserted_at
    }
  end
end
