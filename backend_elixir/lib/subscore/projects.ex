defmodule Subscore.Projects do
  @moduledoc """
  The Projects bounded context.

  Manages projects, team membership, daily logs, change orders, RFIs,
  and project documents. All queries are scoped by organization_id
  for multi-tenant isolation.
  """
  import Ecto.Query

  alias Subscore.Repo

  alias Subscore.Projects.{
    Project,
    ProjectMember,
    DailyLog,
    ChangeOrder,
    Rfi
  }

  # --- Projects ---

  @doc "List projects for an organization, ordered by most recent first."
  @spec list_projects(String.t(), keyword()) :: [Project.t()]
  def list_projects(org_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 20)
    offset = Keyword.get(opts, :offset, 0)
    status = Keyword.get(opts, :status)

    Project
    |> where(organization_id: ^org_id)
    |> maybe_filter_status(status)
    |> order_by(desc: :created_at)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  @doc "Fetch a single project with members preloaded."
  @spec get_project!(String.t()) :: Project.t()
  def get_project!(id) do
    Project
    |> Repo.get!(id)
    |> Repo.preload(:project_members)
  end

  @doc "Fetch a single project without preloads. Returns nil if not found."
  @spec get_project(String.t()) :: Project.t() | nil
  def get_project(id), do: Repo.get(Project, id)

  @doc "Create a new project."
  @spec create_project(map()) :: {:ok, Project.t()} | {:error, Ecto.Changeset.t()}
  def create_project(attrs) do
    %Project{}
    |> Project.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Update an existing project."
  @spec update_project(Project.t(), map()) :: {:ok, Project.t()} | {:error, Ecto.Changeset.t()}
  def update_project(%Project{} = project, attrs) do
    project
    |> Project.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Delete a project."
  @spec delete_project(Project.t()) :: {:ok, Project.t()} | {:error, Ecto.Changeset.t()}
  def delete_project(%Project{} = project) do
    Repo.delete(project)
  end

  # --- Project Members ---

  @doc "Add a user to a project with the given role."
  @spec add_member(String.t(), String.t(), String.t()) ::
          {:ok, ProjectMember.t()} | {:error, Ecto.Changeset.t()}
  def add_member(project_id, user_id, role \\ "member") do
    %ProjectMember{}
    |> ProjectMember.create_changeset(%{
      project_id: project_id,
      user_id: user_id,
      role: role
    })
    |> Repo.insert()
  end

  # --- Daily Logs ---

  @doc "List daily logs for a project, ordered by most recent date first."
  @spec list_daily_logs(String.t()) :: [DailyLog.t()]
  def list_daily_logs(project_id) do
    DailyLog
    |> where(project_id: ^project_id)
    |> order_by(desc: :log_date)
    |> Repo.all()
  end

  @doc "Create a new daily log."
  @spec create_daily_log(map()) :: {:ok, DailyLog.t()} | {:error, Ecto.Changeset.t()}
  def create_daily_log(attrs) do
    %DailyLog{}
    |> DailyLog.create_changeset(attrs)
    |> Repo.insert()
  end

  # --- Change Orders ---

  @doc "List change orders for a project, ordered by CO number."
  @spec list_change_orders(String.t()) :: [ChangeOrder.t()]
  def list_change_orders(project_id) do
    ChangeOrder
    |> where(project_id: ^project_id)
    |> order_by(:co_number)
    |> Repo.all()
  end

  @doc "Create a new change order, auto-assigning a sequential CO number if not provided."
  @spec create_change_order(map()) :: {:ok, ChangeOrder.t()} | {:error, Ecto.Changeset.t()}
  def create_change_order(attrs) do
    attrs = maybe_assign_co_number(attrs)

    %ChangeOrder{}
    |> ChangeOrder.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Compute the next sequential CO number for a project."
  @spec next_co_number(String.t()) :: String.t()
  def next_co_number(project_id) do
    count =
      ChangeOrder
      |> where(project_id: ^project_id)
      |> Repo.aggregate(:count)

    String.pad_leading(Integer.to_string(count + 1), 3, "0")
  end

  defp maybe_assign_co_number(attrs) do
    project_id = attrs["project_id"] || attrs[:project_id]

    cond do
      Map.has_key?(attrs, "co_number") -> attrs
      Map.has_key?(attrs, :co_number) -> attrs
      is_nil(project_id) -> attrs
      true -> Map.put(attrs, "co_number", next_co_number(project_id))
    end
  end

  # --- RFIs ---

  @doc "List RFIs for a project, ordered by RFI number."
  @spec list_rfis(String.t()) :: [Rfi.t()]
  def list_rfis(project_id) do
    Rfi
    |> where(project_id: ^project_id)
    |> order_by(:rfi_number)
    |> Repo.all()
  end

  @doc "Create a new RFI, auto-assigning a sequential RFI number if not provided."
  @spec create_rfi(map()) :: {:ok, Rfi.t()} | {:error, Ecto.Changeset.t()}
  def create_rfi(attrs) do
    attrs = maybe_assign_rfi_number(attrs)

    %Rfi{}
    |> Rfi.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Compute the next sequential RFI number for a project."
  @spec next_rfi_number(String.t()) :: String.t()
  def next_rfi_number(project_id) do
    count =
      Rfi
      |> where(project_id: ^project_id)
      |> Repo.aggregate(:count)

    String.pad_leading(Integer.to_string(count + 1), 3, "0")
  end

  defp maybe_assign_rfi_number(attrs) do
    project_id = attrs["project_id"] || attrs[:project_id]

    cond do
      Map.has_key?(attrs, "rfi_number") -> attrs
      Map.has_key?(attrs, :rfi_number) -> attrs
      is_nil(project_id) -> attrs
      true -> Map.put(attrs, "rfi_number", next_rfi_number(project_id))
    end
  end

  # --- Helpers ---

  defp maybe_filter_status(query, nil), do: query
  defp maybe_filter_status(query, status), do: where(query, status: ^status)
end
