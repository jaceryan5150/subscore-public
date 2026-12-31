defmodule Subscore.Accounts do
  @moduledoc """
  The Accounts bounded context — organizations and users.
  """
  import Ecto.Query

  alias Subscore.Repo
  alias Subscore.Accounts.{Organization, User}

  # --- Organizations ---

  @doc "List all organization IDs (for periodic background jobs)."
  @spec list_organization_ids() :: [String.t()]
  def list_organization_ids do
    Organization
    |> select([o], o.id)
    |> Repo.all()
  end

  def create_organization(attrs) do
    %Organization{}
    |> Organization.changeset(attrs)
    |> Repo.insert()
  end

  def get_organization!(id), do: Repo.get!(Organization, id)

  # --- Users ---

  @doc "Fetch a user by ID. Raises Ecto.NoResultsError if not found."
  @spec get_user!(String.t()) :: User.t()
  def get_user!(id), do: Repo.get!(User, id)

  def create_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Create a user provisioned via Supabase Auth (no local password)."
  @spec create_supabase_user(map()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def create_supabase_user(attrs) do
    %User{}
    |> User.supabase_changeset(attrs)
    |> Repo.insert()
  end

  def get_user_by_email(email) do
    Repo.get_by(User, email: email)
  end

  def authenticate_user(email, password) do
    user = get_user_by_email(email)

    cond do
      user && Bcrypt.verify_pass(password, user.hashed_password) ->
        {:ok, user}

      user ->
        {:error, :invalid_credentials}

      true ->
        Bcrypt.no_user_verify()
        {:error, :invalid_credentials}
    end
  end
end
