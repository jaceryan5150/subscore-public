defmodule Subscore.Substrate.SigningRequest do
  @moduledoc """
  A digital signing request sent through Documenso.

  Tracks the lifecycle of a contract signing: draft, sent to signers,
  completed, or declined. Links back to the source contract and the
  user who initiated the request.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @statuses ~w(draft sent completed declined)

  @create_fields [
    :documenso_document_id,
    :status,
    :signers,
    :sent_at,
    :completed_at,
    :contract_id,
    :organization_id,
    :created_by_user_id
  ]

  @update_fields @create_fields -- [:contract_id, :organization_id, :created_by_user_id]

  schema "signing_requests" do
    field :documenso_document_id, :string
    field :status, :string, default: "draft"
    field :signers, {:array, :map}, default: []
    field :sent_at, :naive_datetime
    field :completed_at, :naive_datetime

    belongs_to :contract, Subscore.Contracts.Contract, foreign_key: :contract_id
    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id
    belongs_to :created_by, Subscore.Accounts.User, foreign_key: :created_by_user_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @doc "Changeset for creating a signing request. Requires contract, org, and creator."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(signing_request, attrs) do
    signing_request
    |> cast(attrs, @create_fields)
    |> validate_required([:contract_id, :organization_id, :created_by_user_id])
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:contract_id)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:created_by_user_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating signing request status and metadata."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(signing_request, attrs) do
    signing_request
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:status, @statuses)
  end
end
