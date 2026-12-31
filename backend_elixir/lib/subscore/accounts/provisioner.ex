defmodule Subscore.Accounts.Provisioner do
  @moduledoc """
  Finds or creates a user from Supabase JWT claims.

  Lookup order:
  1. Match by `supabase_user_id` (existing Supabase user)
  2. Match by email (existing user, link Supabase identity)
  3. No match → create new org + user (self-serve onboarding)
  """

  alias Subscore.{Accounts, Repo}
  alias Subscore.Accounts.User

  @spec find_or_create(String.t(), map()) :: {:ok, User.t()} | {:error, term()}
  def find_or_create(supabase_user_id, claims) do
    case Repo.get_by(User, supabase_user_id: supabase_user_id) do
      %User{} = user ->
        {:ok, user}

      nil ->
        link_or_create(supabase_user_id, claims)
    end
  end

  defp link_or_create(supabase_user_id, %{"email" => email}) when is_binary(email) do
    case Repo.get_by(User, email: email) do
      %User{} = user ->
        user
        |> Ecto.Changeset.change(%{supabase_user_id: supabase_user_id})
        |> Repo.update()

      nil ->
        create_with_org(supabase_user_id, email)
    end
  end

  defp link_or_create(_supabase_user_id, _claims), do: {:error, :no_email_in_claims}

  defp create_with_org(supabase_user_id, email) do
    org_name = email_to_org_name(email)

    Ecto.Multi.new()
    |> Ecto.Multi.run(:org, fn _repo, _changes ->
      Accounts.create_organization(%{name: org_name})
    end)
    |> Ecto.Multi.run(:user, fn _repo, %{org: org} ->
      Accounts.create_supabase_user(%{
        email: email,
        supabase_user_id: supabase_user_id,
        organization_id: org.id
      })
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{user: user}} -> {:ok, user}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  defp email_to_org_name(email) do
    email
    |> String.split("@")
    |> List.last()
    |> String.split(".")
    |> List.first()
    |> String.capitalize()
  end
end
