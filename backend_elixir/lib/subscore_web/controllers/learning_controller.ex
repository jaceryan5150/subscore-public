defmodule SubscoreWeb.LearningController do
  @moduledoc """
  Accepts behavioral signals from the frontend.

  POST /api/learning/events receives an array of signal events,
  validates signal types, and delegates to SignalCollector.
  """
  use SubscoreWeb, :controller

  alias Subscore.Intelligence.SignalCollector
  alias Subscore.Intelligence.BehavioralSignal

  @valid_signal_types BehavioralSignal.signal_types()

  @doc "Record an array of behavioral signal events."
  @spec record(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def record(conn, %{"events" => events}) when is_list(events) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    {recorded, rejected} =
      Enum.reduce(events, {0, 0}, fn event, {rec, rej} ->
        signal_type = Map.get(event, "signal_type")

        if signal_type in @valid_signal_types do
          SignalCollector.record(%{
            organization_id: org_id,
            user_id: user_id,
            signal_type: signal_type,
            entity_type: Map.get(event, "entity_type"),
            entity_id: Map.get(event, "entity_id"),
            value: Map.get(event, "value", %{})
          })

          {rec + 1, rej}
        else
          {rec, rej + 1}
        end
      end)

    json(conn, %{recorded: recorded, rejected: rejected})
  end

  def record(conn, _params) do
    conn |> put_status(400) |> json(%{error: "events array is required"})
  end
end
