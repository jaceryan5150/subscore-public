defmodule SubscoreWeb.ProjectController do
  @moduledoc """
  REST controller for construction projects and nested resources.

  Manages CRUD operations on projects plus nested endpoints for
  project members, daily logs, change orders, and RFIs. Every action
  enforces multi-tenant isolation by matching the project's
  `organization_id` against `conn.assigns.organization_id`.
  """
  use SubscoreWeb, :controller

  import SubscoreWeb.ErrorHelpers, only: [format_errors: 1]

  alias Subscore.Projects
  alias Subscore.Repo

  # --- Projects ---

  @doc "List projects for the authenticated user's organization."
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, params) do
    org_id = conn.assigns.organization_id
    limit = Map.get(params, "limit", "20") |> String.to_integer()
    offset = Map.get(params, "offset", "0") |> String.to_integer()
    status = Map.get(params, "status")

    projects =
      Projects.list_projects(org_id, limit: limit, offset: offset, status: status)

    json(conn, %{
      projects: Enum.map(projects, &project_json/1),
      total: length(projects)
    })
  end

  @doc "Show a single project with its members preloaded."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(id) do
      %{organization_id: ^org_id} = project ->
        project = Repo.preload(project, :project_members)
        json(conn, %{project: project_detail_json(project)})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Create a new project scoped to the authenticated user's organization."
  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"project" => project_params}) do
    org_id = conn.assigns.organization_id

    attrs =
      project_params
      |> Map.put("organization_id", org_id)

    case Projects.create_project(attrs) do
      {:ok, project} ->
        conn
        |> put_status(:created)
        |> json(%{project: project_json(project)})

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: format_errors(changeset)})
    end
  end

  @doc "Update an existing project. Returns 404 if not found or belongs to another org."
  @spec update(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def update(conn, %{"id" => id, "project" => project_params}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(id) do
      %{organization_id: ^org_id} = project ->
        case Projects.update_project(project, project_params) do
          {:ok, updated} ->
            json(conn, %{project: project_json(updated)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Delete a project. Returns 204 on success, 404 if not found or wrong org."
  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(id) do
      %{organization_id: ^org_id} = project ->
        {:ok, _} = Projects.delete_project(project)
        send_resp(conn, :no_content, "")

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  # --- Members ---

  @doc "Add a user as a member of a project with an optional role."
  @spec add_member(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def add_member(conn, %{"project_id" => project_id, "user_id" => user_id} = params) do
    org_id = conn.assigns.organization_id
    role = Map.get(params, "role", "member")

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        case Projects.add_member(project_id, user_id, role) do
          {:ok, member} ->
            conn
            |> put_status(:created)
            |> json(%{member: member_json(member)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  # --- Daily Logs ---

  @doc "List daily logs for a project, ordered by most recent date first."
  @spec daily_logs(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def daily_logs(conn, %{"project_id" => project_id}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        logs = Projects.list_daily_logs(project_id)
        json(conn, %{daily_logs: Enum.map(logs, &daily_log_json/1)})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Create a daily log entry for a project."
  @spec create_daily_log(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create_daily_log(conn, %{"project_id" => project_id, "daily_log" => log_params}) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        attrs =
          log_params
          |> Map.put("project_id", project_id)
          |> Map.put("created_by_user_id", user_id)

        case Projects.create_daily_log(attrs) do
          {:ok, log} ->
            conn
            |> put_status(:created)
            |> json(%{daily_log: daily_log_json(log)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  # --- Change Orders ---

  @doc "List change orders for a project, ordered by CO number."
  @spec change_orders(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def change_orders(conn, %{"project_id" => project_id}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        cos = Projects.list_change_orders(project_id)
        json(conn, %{change_orders: Enum.map(cos, &change_order_json/1)})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Create a change order for a project. CO number is auto-assigned."
  @spec create_change_order(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create_change_order(conn, %{"project_id" => project_id, "change_order" => co_params}) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        attrs =
          co_params
          |> Map.put("project_id", project_id)
          |> Map.put("created_by_user_id", user_id)

        case Projects.create_change_order(attrs) do
          {:ok, co} ->
            conn
            |> put_status(:created)
            |> json(%{change_order: change_order_json(co)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  # --- RFIs ---

  @doc "List RFIs for a project, ordered by RFI number."
  @spec rfis(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def rfis(conn, %{"project_id" => project_id}) do
    org_id = conn.assigns.organization_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        rfi_list = Projects.list_rfis(project_id)
        json(conn, %{rfis: Enum.map(rfi_list, &rfi_json/1)})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  @doc "Create an RFI for a project. RFI number is auto-assigned."
  @spec create_rfi(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create_rfi(conn, %{"project_id" => project_id, "rfi" => rfi_params}) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    case Projects.get_project(project_id) do
      %{organization_id: ^org_id} ->
        attrs =
          rfi_params
          |> Map.put("project_id", project_id)
          |> Map.put("created_by_user_id", user_id)

        case Projects.create_rfi(attrs) do
          {:ok, rfi} ->
            conn
            |> put_status(:created)
            |> json(%{rfi: rfi_json(rfi)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Project not found"})
    end
  end

  # --- JSON serializers ---

  defp project_json(project) do
    %{
      id: project.id,
      name: project.name,
      description: project.description,
      status: project.status,
      projectNumber: project.project_number,
      address: project.address,
      city: project.city,
      state: project.state,
      zipCode: project.zip_code,
      gcName: project.gc_name,
      ownerName: project.owner_name,
      architectName: project.architect_name,
      contractAmount: project.contract_amount,
      currentAmount: project.current_amount,
      startDate: project.start_date,
      estimatedEndDate: project.estimated_end_date,
      actualEndDate: project.actual_end_date,
      organizationId: project.organization_id,
      createdAt: project.created_at
    }
  end

  defp project_detail_json(project) do
    project_json(project)
    |> Map.put(:members, Enum.map(project.project_members, &member_json/1))
  end

  defp member_json(member) do
    %{
      id: member.id,
      role: member.role,
      userId: member.user_id,
      projectId: member.project_id,
      createdAt: member.created_at
    }
  end

  defp daily_log_json(log) do
    %{
      id: log.id,
      logDate: log.log_date,
      weatherCondition: log.weather_condition,
      tempHigh: log.temp_high,
      tempLow: log.temp_low,
      crewCount: log.crew_count,
      hoursWorked: log.hours_worked,
      workPerformed: log.work_performed,
      materialsUsed: log.materials_used,
      equipmentUsed: log.equipment_used,
      delays: log.delays,
      visitors: log.visitors,
      notes: log.notes,
      projectId: log.project_id,
      createdAt: log.created_at
    }
  end

  defp change_order_json(co) do
    %{
      id: co.id,
      coNumber: co.co_number,
      title: co.title,
      description: co.description,
      reason: co.reason,
      status: co.status,
      amount: co.amount,
      markupPercent: co.markup_percent,
      daysAdded: co.days_added,
      impactAnalysis: co.impact_analysis,
      approvedBy: co.approved_by,
      approvedAt: co.approved_at,
      projectId: co.project_id,
      contractId: co.contract_id,
      createdAt: co.created_at
    }
  end

  defp rfi_json(rfi) do
    %{
      id: rfi.id,
      rfiNumber: rfi.rfi_number,
      subject: rfi.subject,
      question: rfi.question,
      answer: rfi.answer,
      status: rfi.status,
      priority: rfi.priority,
      assignedTo: rfi.assigned_to,
      respondedBy: rfi.responded_by,
      dateSent: rfi.date_sent,
      dateRequired: rfi.date_required,
      dateAnswered: rfi.date_answered,
      suggestedResponse: rfi.suggested_response,
      projectId: rfi.project_id,
      createdAt: rfi.created_at
    }
  end
end
