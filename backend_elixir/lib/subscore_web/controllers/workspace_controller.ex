defmodule SubscoreWeb.WorkspaceController do
  @moduledoc """
  Serves the composed workspace state: desk + cabinet + conversation.

  This is the agent-native entry point — the single endpoint that answers
  "what does the user see?" Called on page load and after reconnection.
  """
  use SubscoreWeb, :controller

  alias Subscore.{Intelligence, Integrations, Projects}

  @desk_limit 5

  @doc "GET /api/workspace — composed workspace state."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, _params) do
    org_id = conn.assigns.organization_id

    desk_items = Intelligence.list_desk_items(org_id, limit: @desk_limit)
    total_desk = Intelligence.count_active_desk_items(org_id)
    projects = Projects.list_projects(org_id)
    latest_insight = Intelligence.get_latest_insight(org_id)
    connections = Integrations.list_connections(org_id)

    json(conn, %{
      desk: %{
        items: Enum.map(desk_items, &serialize_desk_item/1),
        total: total_desk,
        overflow: max(total_desk - @desk_limit, 0)
      },
      cabinet: %{
        projects: Enum.map(projects, &serialize_project/1)
      },
      integrations: %{
        connections: Enum.map(connections, &serialize_connection/1),
        total: length(connections)
      },
      conversation: %{
        latestInsight: serialize_insight(latest_insight)
      }
    })
  end

  defp serialize_desk_item(item) do
    %{
      id: item.id,
      title: item.title,
      description: item.description,
      urgencyScore: item.urgency_score,
      itemType: item.item_type,
      sourceType: item.source_type,
      sourceId: item.source_id,
      projectId: item.project_id,
      status: item.status,
      metadata: item.metadata,
      createdAt: item.inserted_at
    }
  end

  defp serialize_project(project) do
    %{
      id: project.id,
      name: project.name,
      status: project.status,
      gcName: project.gc_name,
      address: project.address,
      startDate: project.start_date,
      endDate: project.estimated_end_date,
      createdAt: project.created_at
    }
  end

  defp serialize_connection(connection) do
    %{
      id: connection.id,
      provider: connection.provider,
      status: connection.status,
      scopes: connection.scopes,
      lastSyncedAt: connection.last_synced_at,
      createdAt: connection.inserted_at
    }
  end

  defp serialize_insight(nil), do: nil

  defp serialize_insight(insight) do
    %{
      id: insight.id,
      insightType: insight.insight_type,
      title: insight.title,
      description: insight.description,
      confidence: insight.confidence,
      createdAt: insight.inserted_at
    }
  end
end
