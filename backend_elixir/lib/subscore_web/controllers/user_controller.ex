defmodule SubscoreWeb.UserController do
  @moduledoc "Lists organization users for team views and profile pages."
  use SubscoreWeb, :controller

  import Ecto.Query
  alias Subscore.Repo
  alias Subscore.Accounts.User

  @doc "GET /api/users — list all users in the organization."
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, _params) do
    org_id = conn.assigns.organization_id

    users =
      User
      |> where(organization_id: ^org_id)
      |> order_by(asc: :first_name)
      |> Repo.all()

    json(conn, %{users: Enum.map(users, &serialize_user/1)})
  end

  @spec serialize_user(User.t()) :: map()
  defp serialize_user(user) do
    %{
      id: user.id,
      email: user.email,
      firstName: user.first_name,
      lastName: user.last_name,
      role: user.role,
      createdAt: user.created_at
    }
  end
end
