defmodule SubscoreWeb.AnalysisChannel do
  use Phoenix.Channel

  alias Subscore.Contracts

  @doc """
  Join `analysis:{id}` topic.

  Verifies that the analysis belongs to the user's organization.
  Returns current analysis status on join.
  """
  @impl true
  def join("analysis:" <> analysis_id, _params, socket) do
    org_id = socket.assigns.organization_id

    case Contracts.get_analysis_with_contract(analysis_id) do
      %{contract: %{organization_id: ^org_id}} = analysis ->
        reply = %{
          analysisId: analysis_id,
          status: analysis.status
        }

        {:ok, reply, socket}

      nil ->
        {:error, %{reason: "analysis not found"}}

      _ ->
        {:error, %{reason: "unauthorized"}}
    end
  end

  @impl true
  def handle_info(%{type: event_type} = event, socket) do
    push(socket, to_string(event_type), Map.delete(event, :type))
    {:noreply, socket}
  end
end
