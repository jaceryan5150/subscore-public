defmodule Subscore.Substrate.Pipeline.Embedder do
  @moduledoc """
  Phase 3b: Generate vector embeddings for document text.
  Uses Kernel.EmbeddingClient (OpenAI text-embedding-3-small).
  Chunks large documents with sliding window.
  Stores results in document_embeddings table via pgvector.
  """

  alias Subscore.Kernel.EmbeddingClient
  alias Subscore.Substrate.DocumentEmbedding
  alias Subscore.Repo

  # Spec: 8K token single-doc threshold, 1000 token chunks, 200 token overlap
  # Approximation: 1 token ≈ 4 chars
  @single_doc_max_chars 32_000
  @chunk_size_chars 4_000
  @chunk_overlap_chars 800
  @model "text-embedding-3-small"
  @dimensions 1536

  @doc "Generate and store embeddings. Non-fatal on failure."
  @spec run(map()) :: {:ok, map()} | {:error, term(), map()}
  def run(state) do
    chunks = chunk_text(state.extraction.raw_text)

    case embed_chunks(chunks, state) do
      {:ok, count} ->
        embedding = %{
          model: @model,
          dimensions: @dimensions,
          chunk_count: count
        }

        {:ok, put_in(state, [:embedding], embedding)}

      {:error, reason} ->
        # Non-fatal — log but don't fail pipeline
        {:ok, update_in(state, [:system, :errors], &[{:embedder, reason} | &1])}
    end
  end

  defp chunk_text(text) when is_binary(text) and byte_size(text) <= @single_doc_max_chars do
    [text]
  end

  defp chunk_text(text) when is_binary(text) do
    words = String.split(text)
    chunk_words(words, @chunk_size_chars, @chunk_overlap_chars)
  end

  defp chunk_text(_), do: [""]

  defp chunk_words(words, chunk_size_chars, overlap_chars) do
    words_per_chunk = div(chunk_size_chars, 5)
    step = words_per_chunk - div(overlap_chars, 5)

    words
    |> Enum.chunk_every(words_per_chunk, max(step, 1), :discard)
    |> Enum.map(&Enum.join(&1, " "))
  end

  defp embed_chunks([single_chunk], state) do
    case EmbeddingClient.generate(single_chunk) do
      {:ok, vector} ->
        save_embedding(state, vector, single_chunk, 0)
        {:ok, 1}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp embed_chunks(chunks, state) do
    case EmbeddingClient.generate_batch(chunks) do
      {:ok, vectors} ->
        chunks
        |> Enum.zip(vectors)
        |> Enum.with_index()
        |> Enum.each(fn {{chunk_text, vector}, index} ->
          save_embedding(state, vector, chunk_text, index)
        end)

        {:ok, length(vectors)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp save_embedding(state, vector, chunk_text, chunk_index) do
    attrs = %{
      entity_type: "document",
      entity_id: state.context.document_id,
      embedding: vector,
      model: @model,
      input_token_count: div(byte_size(chunk_text), 4),
      chunk_index: chunk_index,
      chunk_text: String.slice(chunk_text, 0, 5000),
      organization_id: state.context.organization_id
    }

    %DocumentEmbedding{}
    |> DocumentEmbedding.create_changeset(attrs)
    |> Repo.insert(on_conflict: :nothing)
  end
end
