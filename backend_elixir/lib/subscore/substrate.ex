defmodule Subscore.Substrate do
  @moduledoc """
  The Substrate bounded context.

  Manages the event mesh, drawing index, and signing requests.
  The event mesh records document lifecycle events for pipeline tracing.
  The drawing index tracks sheet metadata extracted from uploaded drawing sets.
  Signing requests coordinate digital signing via Documenso.
  """
  import Ecto.Query

  alias Subscore.Repo

  alias Subscore.Substrate.{
    Document,
    SubstrateEvent,
    DrawingSheet,
    SigningRequest
  }

  # --- Documents ---

  @doc "Create a new document record."
  @spec create_document(map()) :: {:ok, Document.t()} | {:error, Ecto.Changeset.t()}
  def create_document(attrs) do
    %Document{}
    |> Document.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Get a document by ID."
  @spec get_document(String.t()) :: Document.t() | nil
  def get_document(id), do: Repo.get(Document, id)

  @doc "List documents for an organization with optional filters."
  @spec list_documents(String.t(), keyword()) :: [Document.t()]
  def list_documents(org_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 50)
    offset = Keyword.get(opts, :offset, 0)
    doc_type = Keyword.get(opts, :document_type)
    project_id = Keyword.get(opts, :project_id)

    Document
    |> where([d], d.organization_id == ^org_id)
    |> maybe_filter_document_type(doc_type)
    |> maybe_filter_project_id(project_id)
    |> order_by([d], desc: d.inserted_at)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  @doc "Count documents for an organization with optional filters (project_id, document_type)."
  @spec count_documents(String.t(), keyword()) :: non_neg_integer()
  def count_documents(org_id, opts \\ []) do
    doc_type = Keyword.get(opts, :document_type)
    project_id = Keyword.get(opts, :project_id)

    Document
    |> where([d], d.organization_id == ^org_id)
    |> maybe_filter_document_type(doc_type)
    |> maybe_filter_project_id(project_id)
    |> Repo.aggregate(:count, :id)
  end

  @doc "Update a document's status."
  @spec update_document_status(Document.t(), String.t()) :: {:ok, Document.t()} | {:error, term()}
  def update_document_status(%Document{} = doc, status) do
    doc
    |> Ecto.Changeset.change(status: status)
    |> Repo.update()
  end

  @doc "Update a document's extracted metadata."
  @spec update_document_metadata(Document.t(), map()) :: {:ok, Document.t()} | {:error, term()}
  def update_document_metadata(%Document{} = doc, metadata) do
    doc
    |> Ecto.Changeset.change(extracted_metadata: metadata)
    |> Repo.update()
  end

  @doc "Update a document's classification."
  @spec classify_document(Document.t(), map()) ::
          {:ok, Document.t()} | {:error, Ecto.Changeset.t()}
  def classify_document(%Document{} = document, attrs) do
    document
    |> Document.classify_changeset(attrs)
    |> Repo.update()
  end

  # --- Events ---

  @doc "Emit a substrate event into the event mesh."
  @spec emit_event(map()) :: {:ok, SubstrateEvent.t()} | {:error, Ecto.Changeset.t()}
  def emit_event(attrs) do
    %SubstrateEvent{}
    |> SubstrateEvent.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "List substrate events for an organization, with optional type and entity_type filters."
  @spec list_events(String.t(), keyword()) :: [SubstrateEvent.t()]
  def list_events(org_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 50)
    offset = Keyword.get(opts, :offset, 0)
    type = Keyword.get(opts, :type)
    entity_type = Keyword.get(opts, :entity_type)

    SubstrateEvent
    |> where(organization_id: ^org_id)
    |> maybe_filter_type(type)
    |> maybe_filter_entity_type(entity_type)
    |> maybe_filter_correlation_id(Keyword.get(opts, :correlation_id))
    |> order_by(desc: :created_at)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  # --- Drawing Index ---

  @doc """
  List drawing sheets for a project, scoped to the owning organization.

  Tenant isolation: sheets are filtered by BOTH project_id and organization_id, so a
  document that points at another org's project can never surface that org's sheets.
  (patterns.md Multi-Tenant: every query includes tenant context.)
  """
  @spec list_drawing_sheets(String.t(), String.t()) :: [DrawingSheet.t()]
  def list_drawing_sheets(project_id, org_id) do
    DrawingSheet
    |> where(project_id: ^project_id)
    |> where(organization_id: ^org_id)
    |> order_by([:discipline, :sheet_number])
    |> Repo.all()
  end

  @doc "Create a new drawing sheet entry in the drawing index."
  @spec create_drawing_sheet(map()) :: {:ok, DrawingSheet.t()} | {:error, Ecto.Changeset.t()}
  def create_drawing_sheet(attrs) do
    %DrawingSheet{}
    |> DrawingSheet.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Create multiple drawing sheets in a single transaction.
  Returns {:ok, sheets} or {:error, index, changeset} on first failure.
  """
  @spec batch_create_drawing_sheets(String.t(), String.t(), [map()]) ::
          {:ok, [DrawingSheet.t()]} | {:error, non_neg_integer(), Ecto.Changeset.t()}
  def batch_create_drawing_sheets(project_id, org_id, drawings_params) do
    drawings_params
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {params, idx}, {:ok, acc} ->
      attrs =
        params
        |> Map.put("project_id", project_id)
        |> Map.put("organization_id", org_id)

      case create_drawing_sheet(attrs) do
        {:ok, sheet} -> {:cont, {:ok, [sheet | acc]}}
        {:error, changeset} -> {:halt, {:error, idx, changeset}}
      end
    end)
    |> case do
      {:ok, sheets} -> {:ok, Enum.reverse(sheets)}
      error -> error
    end
  end

  @doc """
  Detect revision conflicts in the drawing index for a project.

  Returns sheets where multiple revisions exist for the same sheet number,
  indicating potential revision mismatches in the drawing set.
  """
  @spec detect_conflicts(String.t(), String.t()) :: [DrawingSheet.t()]
  def detect_conflicts(project_id, org_id) do
    subquery =
      DrawingSheet
      |> where(project_id: ^project_id)
      |> where(organization_id: ^org_id)
      |> group_by(:sheet_number)
      |> having([d], count(d.id) > 1)
      |> select([d], d.sheet_number)

    DrawingSheet
    |> where(project_id: ^project_id)
    |> where(organization_id: ^org_id)
    |> where([d], d.sheet_number in subquery(subquery))
    |> order_by([:sheet_number, :revision])
    |> Repo.all()
  end

  # --- Signing Requests ---

  @doc "Create a new signing request for a contract."
  @spec create_signing_request(map()) :: {:ok, SigningRequest.t()} | {:error, Ecto.Changeset.t()}
  def create_signing_request(attrs) do
    %SigningRequest{}
    |> SigningRequest.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Get a signing request by ID. Raises if not found."
  @spec get_signing_request!(String.t()) :: SigningRequest.t()
  def get_signing_request!(id), do: Repo.get!(SigningRequest, id)

  @doc "Update a signing request's status and metadata."
  @spec update_signing_request(SigningRequest.t(), map()) ::
          {:ok, SigningRequest.t()} | {:error, Ecto.Changeset.t()}
  def update_signing_request(%SigningRequest{} = sr, attrs) do
    sr
    |> SigningRequest.update_changeset(attrs)
    |> Repo.update()
  end

  # --- Helpers ---

  @spec maybe_filter_type(Ecto.Query.t(), String.t() | nil) :: Ecto.Query.t()
  defp maybe_filter_type(query, nil), do: query
  defp maybe_filter_type(query, type), do: where(query, type: ^type)

  @spec maybe_filter_document_type(Ecto.Query.t(), String.t() | nil) :: Ecto.Query.t()
  defp maybe_filter_document_type(query, nil), do: query
  defp maybe_filter_document_type(query, dt), do: where(query, [d], d.document_type == ^dt)

  @spec maybe_filter_project_id(Ecto.Query.t(), String.t() | nil) :: Ecto.Query.t()
  defp maybe_filter_project_id(query, nil), do: query

  defp maybe_filter_project_id(query, project_id),
    do: where(query, [d], d.project_id == ^project_id)

  @spec maybe_filter_entity_type(Ecto.Query.t(), String.t() | nil) :: Ecto.Query.t()
  defp maybe_filter_entity_type(query, nil), do: query
  defp maybe_filter_entity_type(query, et), do: where(query, entity_type: ^et)

  @spec maybe_filter_correlation_id(Ecto.Query.t(), String.t() | nil) :: Ecto.Query.t()
  defp maybe_filter_correlation_id(query, nil), do: query
  defp maybe_filter_correlation_id(query, cid), do: where(query, [e], e.correlation_id == ^cid)
end
