defmodule SubscoreWeb.DeskController do
  @moduledoc """
  REST endpoints for the intelligence desk.

  GET /api/desk — returns current desk items sorted by urgency.
  POST /api/desk/:id/dismiss — dismisses a desk item (teaches the system).
  """
  use SubscoreWeb, :controller

  require Logger

  import Ecto.Query

  alias Subscore.Intelligence.{DeskServer, SignalCollector}

  @doc "List current desk items for the authenticated organization."
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, _params) do
    org_id = conn.assigns.organization_id

    {:ok, desk} = DeskServer.get_desk(org_id)

    # Batch-load projects to avoid N+1
    project_ids =
      desk.items
      |> Enum.map(& &1.project_id)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    projects_map =
      case project_ids do
        [] ->
          %{}

        ids ->
          Subscore.Repo.all(
            from p in Subscore.Projects.Project,
              where: p.id in ^ids and p.organization_id == ^org_id
          )
          |> Map.new(&{&1.id, &1})
      end

    items =
      Enum.map(desk.items, fn item ->
        project = Map.get(projects_map, item.project_id)

        %{
          id: item.id,
          title: item.title,
          description: item.description,
          urgency_score: item.urgency_score,
          item_type: item.item_type,
          source_type: item.source_type,
          source_id: item.source_id,
          project_id: item.project_id,
          project_name: project && project.name,
          status: to_string(item.status),
          created_at: item.inserted_at,
          updated_at: item.updated_at,
          metadata: item.metadata
        }
      end)

    json(conn, %{items: items, total_count: desk.total_count})
  end

  @doc "Dismiss a desk item and record the behavioral signal."
  @spec dismiss(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def dismiss(conn, %{"id" => item_id}) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    case DeskServer.dismiss(org_id, item_id) do
      :ok ->
        SignalCollector.record(%{
          organization_id: org_id,
          user_id: user_id,
          signal_type: "card_dismissed",
          entity_type: "desk_item",
          entity_id: item_id
        })

        json(conn, %{status: "dismissed"})

      {:error, :not_found} ->
        conn |> put_status(404) |> json(%{error: "Desk item not found"})

      {:error, reason} ->
        Logger.error("Desk dismiss failed for item #{item_id}: #{inspect(reason)}")
        conn |> put_status(500) |> json(%{error: "Failed to dismiss desk item"})
    end
  end
end
