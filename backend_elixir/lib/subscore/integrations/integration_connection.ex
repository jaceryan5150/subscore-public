defmodule Subscore.Integrations.IntegrationConnection do
  @moduledoc """
  A connection between an organization and an external data provider.

  Tracks OAuth status, granted scopes, and provider-specific configuration.
  Each connection spawns a SyncEngine GenServer for scheduled data ingestion.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(pending active error revoked)
  @providers ~w(google quickbooks bluebeam)

  @create_fields [
    :organization_id,
    :provider,
    :status,
    :scopes,
    :config,
    :connected_by_user_id
  ]

  @update_fields [
    :status,
    :scopes,
    :config,
    :last_synced_at
  ]

  schema "integration_connections" do
    # Identity
    field :provider, :string
    field :status, :string, default: "pending"

    # OAuth
    field :scopes, {:array, :string}, default: []
    field :config, :map, default: %{}

    # Sync tracking
    field :last_synced_at, :utc_datetime_usec

    # Relationships
    belongs_to :organization, Subscore.Accounts.Organization
    belongs_to :connected_by_user, Subscore.Accounts.User, foreign_key: :connected_by_user_id

    has_one :oauth_token, Subscore.Integrations.OAuthToken, foreign_key: :connection_id

    has_many :sync_states, Subscore.Integrations.SyncState, foreign_key: :connection_id

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for creating a new integration connection."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(connection, attrs) do
    connection
    |> cast(attrs, @create_fields)
    |> validate_required([:organization_id, :provider])
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:provider, @providers)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:connected_by_user_id)
    |> unique_constraint([:organization_id, :provider],
      name: :integration_connections_active_provider,
      message: "already has an active connection for this provider"
    )
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing connection. Cannot change org or provider."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(connection, attrs) do
    connection
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
  end
end
