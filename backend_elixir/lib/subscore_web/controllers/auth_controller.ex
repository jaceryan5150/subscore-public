defmodule SubscoreWeb.AuthController do
  use SubscoreWeb, :controller

  alias Subscore.Accounts
  alias Subscore.Auth.Guardian

  def signup(conn, %{"email" => email, "password" => password, "organizationName" => org_name}) do
    with {:ok, org} <- Accounts.create_organization(%{name: org_name}),
         {:ok, user} <-
           Accounts.create_user(%{
             email: email,
             password: password,
             organization_id: org.id,
             role: "admin"
           }),
         {:ok, token, _claims} <- Guardian.encode_and_sign(user) do
      conn
      |> put_status(:created)
      |> json(%{
        accessToken: token,
        user: user_json(user),
        organization: org_json(org)
      })
    else
      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: format_changeset_errors(changeset)})
    end
  end

  def login(conn, %{"email" => email, "password" => password}) do
    case Accounts.authenticate_user(email, password) do
      {:ok, user} ->
        {:ok, token, _claims} = Guardian.encode_and_sign(user)
        org = Accounts.get_organization!(user.organization_id)

        conn
        |> put_status(:ok)
        |> json(%{
          accessToken: token,
          user: user_json(user),
          organization: org_json(org)
        })

      {:error, _reason} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "Invalid email or password"})
    end
  end

  def me(conn, _params) do
    # Read from conn.assigns set by SupabaseAuth plug (not Guardian)
    user_id = conn.assigns[:user_id]
    org_id = conn.assigns[:organization_id]

    user = Accounts.get_user!(user_id)
    org = Accounts.get_organization!(org_id)

    conn
    |> json(%{
      user: user_json(user),
      organization: org_json(org)
    })
  end

  defp user_json(user) do
    %{
      id: user.id,
      email: user.email,
      role: user.role,
      firstName: user.first_name,
      lastName: user.last_name,
      organizationId: user.organization_id,
      createdAt: user.created_at
    }
  end

  defp org_json(org) do
    %{
      id: org.id,
      name: org.name,
      industry: org.industry,
      createdAt: org.created_at
    }
  end

  defp format_changeset_errors(%Ecto.Changeset{} = changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end

  defp format_changeset_errors(error), do: inspect(error)
end
