defmodule Subscore.Substrate.DocumentEmbedding do
  @moduledoc """
  A vector embedding for any entity in the system.

  Stores OpenAI text-embedding-3-small vectors (1536 dims) with
  polymorphic references to the source entity (clause, contract,
  document, estimate, etc.). Supports Matryoshka truncation to
  256 dims when speed matters more than precision.

  Part of the semantic memory tier — enables "find similar contracts",
  "which clauses match this pattern", and cross-document intelligence.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @entity_types ~w(clause contract document estimate project rfi change_order)

  schema "document_embeddings" do
    field :entity_type, :string
    field :entity_id, :string
    field :embedding, Pgvector.Ecto.Vector
    field :model, :string, default: "text-embedding-3-small"
    field :input_token_count, :integer
    field :chunk_index, :integer, default: 0
    field :chunk_text, :string

    belongs_to :organization, Subscore.Accounts.Organization, foreign_key: :organization_id

    timestamps(type: :utc_datetime_usec)
  end

  @create_fields [
    :entity_type,
    :entity_id,
    :embedding,
    :model,
    :input_token_count,
    :chunk_index,
    :chunk_text,
    :organization_id
  ]

  @doc "Changeset for creating a new embedding. Requires entity reference, vector, and org."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(embedding, attrs) do
    embedding
    |> cast(attrs, @create_fields)
    |> validate_required([:entity_type, :entity_id, :embedding, :organization_id])
    |> validate_inclusion(:entity_type, @entity_types)
    |> validate_number(:chunk_index, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:organization_id)
    |> unique_constraint([:entity_type, :entity_id, :chunk_index])
    |> Subscore.Schema.maybe_put_id()
  end
end
