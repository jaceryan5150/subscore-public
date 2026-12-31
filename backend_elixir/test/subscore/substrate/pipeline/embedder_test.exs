defmodule Subscore.Substrate.Pipeline.EmbedderTest do
  use Subscore.DataCase, async: true

  alias Subscore.Substrate.Pipeline.Embedder
  alias Subscore.Kernel.EmbeddingClient.Mock, as: MockEmbed

  @sample_vector List.duplicate(0.1, 1536)

  setup do
    MockEmbed.clear_responses()
    on_exit(fn -> MockEmbed.clear_responses() end)
    :ok
  end

  describe "run/1" do
    test "generates and stores embedding for short document" do
      MockEmbed.set_response(fn text, _opts ->
        assert is_binary(text)
        {:ok, @sample_vector}
      end)

      state = %{
        context: %{document_id: Ecto.UUID.generate(), organization_id: Ecto.UUID.generate()},
        extraction: %{raw_text: "Short document text for embedding."},
        embedding: %{},
        system: %{errors: []}
      }

      assert {:ok, updated} = Embedder.run(state)
      assert updated.embedding.model == "text-embedding-3-small"
      assert updated.embedding.dimensions == 1536
      assert updated.embedding.chunk_count >= 1
    end

    test "chunks long documents" do
      # Must exceed @single_doc_max_chars (32,000) to trigger chunking
      long_text = String.duplicate("word ", 7000)

      MockEmbed.set_batch_response(fn texts, _opts ->
        vectors = Enum.map(texts, fn _ -> @sample_vector end)
        {:ok, vectors}
      end)

      state = %{
        context: %{document_id: Ecto.UUID.generate(), organization_id: Ecto.UUID.generate()},
        extraction: %{raw_text: long_text},
        embedding: %{},
        system: %{errors: []}
      }

      assert {:ok, updated} = Embedder.run(state)
      assert updated.embedding.chunk_count > 1
    end

    test "handles embedding failure gracefully" do
      MockEmbed.set_response({:error, :api_error})

      state = %{
        context: %{document_id: Ecto.UUID.generate(), organization_id: Ecto.UUID.generate()},
        extraction: %{raw_text: "Some text."},
        embedding: %{},
        system: %{errors: []}
      }

      # Non-fatal — returns ok with error logged
      assert {:ok, updated} = Embedder.run(state)
      assert Enum.any?(updated.system.errors, fn {phase, _} -> phase == :embedder end)
    end
  end
end
