defmodule Subscore.Repo.Migrations.AddVectorAndFtsInfrastructure do
  @moduledoc """
  Adds AI-native intelligence infrastructure:

  1. pgvector extension — semantic memory tier (document/clause embeddings)
  2. pg_trgm extension — fast trigram-based text search
  3. document_embeddings table — vector storage for similarity search
  4. GIN trigram indexes — full-text search on clauses, contracts, estimates
  """
  use Ecto.Migration

  def up do
    # =========================================================================
    # Extensions
    # =========================================================================

    # pgvector: semantic similarity search (find similar contracts, clauses)
    execute "CREATE EXTENSION IF NOT EXISTS vector"

    # pg_trgm: trigram-based fuzzy text search + GIN indexes
    execute "CREATE EXTENSION IF NOT EXISTS pg_trgm"

    # =========================================================================
    # Document Embeddings Table (Semantic Memory Tier)
    # =========================================================================
    #
    # Stores vector embeddings for any entity in the system.
    # OpenAI text-embedding-3-small at 1536 dims, with Matryoshka support
    # for truncation to 256 dims when speed > precision.
    #
    # entity_type + entity_id = polymorphic reference to source record
    # (clause, contract, document, estimate, etc.)

    create table(:document_embeddings, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      # Polymorphic source reference
      add :entity_type, :string, null: false
      add :entity_id, :string, null: false

      # The embedding vector (1536 dims = text-embedding-3-small full resolution)
      add :embedding, :vector, size: 1536

      # Embedding metadata
      add :model, :string, null: false, default: "text-embedding-3-small"
      add :input_token_count, :integer
      add :chunk_index, :integer, default: 0
      add :chunk_text, :text

      timestamps(type: :utc_datetime_usec)
    end

    create index(:document_embeddings, [:organization_id])
    create index(:document_embeddings, [:entity_type, :entity_id])
    create unique_index(:document_embeddings, [:entity_type, :entity_id, :chunk_index])

    # HNSW index for fast approximate nearest neighbor search
    # m=16, ef_construction=64 are good defaults for <1M vectors
    execute """
    CREATE INDEX document_embeddings_vector_idx
    ON document_embeddings
    USING hnsw (embedding vector_cosine_ops)
    WITH (m = 16, ef_construction = 64)
    """

    # =========================================================================
    # Full-Text Search Indexes (pg_trgm GIN)
    # =========================================================================
    #
    # Enable fast LIKE/ILIKE and similarity() queries on text columns.
    # These power the AI command bar, clause search, and contract search.

    # Clauses: search by heading and clause text
    execute """
    CREATE INDEX clauses_heading_trgm_idx ON clauses
    USING gin (heading gin_trgm_ops)
    """

    execute """
    CREATE INDEX clauses_text_trgm_idx ON clauses
    USING gin (text gin_trgm_ops)
    """

    # Contracts: search by title and gc_name
    execute """
    CREATE INDEX contracts_title_trgm_idx ON contracts
    USING gin (title gin_trgm_ops)
    """

    execute """
    CREATE INDEX contracts_gc_name_trgm_idx ON contracts
    USING gin (gc_name gin_trgm_ops)
    WHERE gc_name IS NOT NULL
    """

    # Estimates: search by name and job_name
    execute """
    CREATE INDEX estimates_name_trgm_idx ON estimates
    USING gin (name gin_trgm_ops)
    """

    execute """
    CREATE INDEX estimates_job_name_trgm_idx ON estimates
    USING gin (job_name gin_trgm_ops)
    WHERE job_name IS NOT NULL
    """

    # Projects: search by name
    execute """
    CREATE INDEX projects_name_trgm_idx ON projects
    USING gin (name gin_trgm_ops)
    """

    # Desk items: search by title and description
    execute """
    CREATE INDEX desk_items_title_trgm_idx ON desk_items
    USING gin (title gin_trgm_ops)
    """
  end

  def down do
    # Drop FTS indexes
    execute "DROP INDEX IF EXISTS desk_items_title_trgm_idx"
    execute "DROP INDEX IF EXISTS projects_name_trgm_idx"
    execute "DROP INDEX IF EXISTS estimates_job_name_trgm_idx"
    execute "DROP INDEX IF EXISTS estimates_name_trgm_idx"
    execute "DROP INDEX IF EXISTS contracts_gc_name_trgm_idx"
    execute "DROP INDEX IF EXISTS contracts_title_trgm_idx"
    execute "DROP INDEX IF EXISTS clauses_text_trgm_idx"
    execute "DROP INDEX IF EXISTS clauses_heading_trgm_idx"

    # Drop embeddings table (indexes drop with it)
    drop table(:document_embeddings)

    # Drop extensions
    execute "DROP EXTENSION IF EXISTS pg_trgm"
    execute "DROP EXTENSION IF EXISTS vector"
  end
end
