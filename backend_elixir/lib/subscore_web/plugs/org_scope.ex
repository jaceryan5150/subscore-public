defmodule SubscoreWeb.Plugs.OrgScope do
  @moduledoc """
  Extracts the current user's organization_id and makes it available
  in conn.assigns for multi-tenant query scoping.
  """
  import Plug.Conn
  alias Subscore.Auth.Guardian

  def init(opts), do: opts

  def call(conn, _opts) do
    case Guardian.Plug.current_resource(conn) do
      %{id: user_id, organization_id: org_id} ->
        conn
        |> assign(:organization_id, org_id)
        |> assign(:user_id, user_id)

      _ ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(401, Jason.encode!(%{error: "unauthorized"}))
        |> halt()
    end
  end
end
