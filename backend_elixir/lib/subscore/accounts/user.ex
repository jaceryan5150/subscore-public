defmodule Subscore.Accounts.User do
  @moduledoc """
  An organization member with email-based identity.

  Supports both local password authentication (via `registration_changeset/2`)
  and Supabase-managed authentication (via `supabase_changeset/2`). Supabase
  users have no local `hashed_password` — identity is delegated to Supabase Auth.
  """

  use Subscore.Schema

  @type t :: %__MODULE__{}

  # Maps to existing "users" table created by Prisma
  schema "users" do
    field :email, :string
    field :hashed_password, :string, source: :hashed_password
    field :role, :string, default: "member"
    field :first_name, :string, source: :first_name
    field :last_name, :string, source: :last_name
    field :last_login_at, :naive_datetime, source: :last_login_at
    field :supabase_user_id, :string

    # Virtual field for registration/login — never persisted
    field :password, :string, virtual: true

    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id

    # Prisma User has created_at but no updated_at
    timestamps(inserted_at: :created_at, updated_at: false, type: :naive_datetime)
  end

  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [
      :email,
      :password,
      :first_name,
      :last_name,
      :role,
      :organization_id,
      :supabase_user_id
    ])
    |> validate_required([:email, :password, :organization_id])
    |> validate_format(:email, ~r/^[^\s]+@[^\s]+$/)
    |> validate_length(:password, min: 8)
    |> unique_constraint(:email)
    |> hash_password()
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for users provisioned via Supabase Auth (no local password)."
  @spec supabase_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def supabase_changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :first_name, :last_name, :role, :organization_id, :supabase_user_id])
    |> validate_required([:email, :organization_id, :supabase_user_id])
    |> validate_format(:email, ~r/^[^\s]+@[^\s]+$/)
    |> unique_constraint(:email)
    |> unique_constraint(:supabase_user_id)
    # hashed_password is NOT NULL in the DB — set a sentinel for Supabase-managed users
    # who authenticate via magic link and have no local password.
    |> put_change(:hashed_password, "supabase-managed")
    |> Subscore.Schema.maybe_put_id()
  end

  defp hash_password(changeset) do
    case get_change(changeset, :password) do
      nil ->
        changeset

      password ->
        put_change(changeset, :hashed_password, Bcrypt.hash_pwd_salt(password))
    end
  end
end
