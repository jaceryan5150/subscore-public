defmodule Subscore.Kernel.EmbeddingClientTest do
  use ExUnit.Case, async: true

  alias Subscore.Kernel.EmbeddingClient
  alias Subscore.Kernel.EmbeddingClient.Mock, as: MockEmbed

  @sample_vector List.duplicate(0.1, 1536)

  setup do
    MockEmbed.clear_responses()
    :ok
  end

  describe "generate/2" do
    test "returns embedding vector on success" do
      MockEmbed.set_response(fn text, _opts ->
        assert text == "test input"
        {:ok, @sample_vector}
      end)

      assert {:ok, vector} = EmbeddingClient.generate("test input")
      assert length(vector) == 1536
    end

    test "returns default vector when no mock response is set" do
      assert {:ok, vector} = EmbeddingClient.generate("any text")
      assert length(vector) == 1536
      assert Enum.all?(vector, &(&1 == 0.1))
    end

    test "returns error on failure" do
      MockEmbed.set_response({:error, :api_error})
      assert {:error, :api_error} = EmbeddingClient.generate("test input")
    end

    test "passes opts to function mock" do
      MockEmbed.set_response(fn _text, opts ->
        assert Keyword.get(opts, :dimensions) == 256
        {:ok, List.duplicate(0.1, 256)}
      end)

      assert {:ok, vector} = EmbeddingClient.generate("text", dimensions: 256)
      assert length(vector) == 256
    end
  end

  describe "generate_batch/2" do
    test "returns multiple vectors" do
      MockEmbed.set_batch_response(fn texts, _opts ->
        assert length(texts) == 2
        {:ok, [@sample_vector, @sample_vector]}
      end)

      assert {:ok, vectors} = EmbeddingClient.generate_batch(["a", "b"])
      assert length(vectors) == 2
    end

    test "returns default vectors when no mock batch response is set" do
      assert {:ok, vectors} = EmbeddingClient.generate_batch(["x", "y", "z"])
      assert length(vectors) == 3
      assert Enum.all?(vectors, fn v -> length(v) == 1536 end)
    end

    test "returns error on batch failure" do
      MockEmbed.set_batch_response({:error, :rate_limited})
      assert {:error, :rate_limited} = EmbeddingClient.generate_batch(["a", "b"])
    end
  end

  describe "Mock.clear_responses/0" do
    test "clears both response and batch_response" do
      MockEmbed.set_response({:error, :forced_error})
      MockEmbed.set_batch_response({:error, :forced_batch_error})
      MockEmbed.clear_responses()

      # Both should revert to defaults after clearing
      assert {:ok, vector} = EmbeddingClient.generate("text")
      assert length(vector) == 1536

      assert {:ok, vectors} = EmbeddingClient.generate_batch(["a"])
      assert length(vectors) == 1
    end
  end
end
