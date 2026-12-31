defmodule Subscore.Integrations.OAuthToken do
  @moduledoc """
  Encrypted OAuth tokens for an integration connection.

  Access and refresh tokens are stored as encrypted binaries using
  AES-256-GCM via Plug.Crypto.MessageEncryptor. Tokens are never
  logged or exposed in API responses.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @create_fields [
    :connection_id,
    :access_token_encrypted,
    :refresh_token_encrypted,
    :token_type,
    :expires_at,
    :scopes
  ]

  @update_fields [
    :access_token_encrypted,
    :refresh_token_encrypted,
    :token_type,
    :expires_at,
    :scopes
  ]

  schema "oauth_tokens" do
    field :access_token_encrypted, :binary
    field :refresh_token_encrypted, :binary
    field :token_type, :string, default: "Bearer"
    field :expires_at, :utc_datetime_usec
    field :scopes, {:array, :string}, default: []

    belongs_to :connection, Subscore.Integrations.IntegrationConnection,
      foreign_key: :connection_id

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for creating OAuth tokens. Requires encrypted access token."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(token, attrs) do
    token
    |> cast(attrs, @create_fields)
    |> validate_required([:connection_id, :access_token_encrypted])
    |> foreign_key_constraint(:connection_id)
    |> unique_constraint(:connection_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for refreshing tokens. Cannot change connection."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(token, attrs) do
    token
    |> cast(attrs, @update_fields)
    |> validate_required([:access_token_encrypted])
  end
end
