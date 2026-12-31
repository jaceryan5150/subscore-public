defmodule Subscore.Kernel.EmbeddingClient do
  @moduledoc """
  Centralized client for vector embedding generation.

  All embedding API access goes through this module.
  Implementation is swappable via application config — OpenAI in production,
  ETS-based mock in tests. Follows the same dispatch pattern as LLM.Gateway.
  """

  @callback generate(String.t(), keyword()) :: {:ok, [float()]} | {:error, term()}
  @callback generate_batch([String.t()], keyword()) :: {:ok, [[float()]]} | {:error, term()}

  @doc "Generate an embedding vector for a text string."
  @spec generate(String.t(), keyword()) :: {:ok, [float()]} | {:error, term()}
  def generate(text, opts \\ []) do
    impl().generate(text, opts)
  end

  @doc "Generate embedding vectors for a batch of text strings."
  @spec generate_batch([String.t()], keyword()) :: {:ok, [[float()]]} | {:error, term()}
  def generate_batch(texts, opts \\ []) do
    impl().generate_batch(texts, opts)
  end

  defp impl do
    Application.get_env(:subscore, :embedding_client, Subscore.Kernel.EmbeddingClient.OpenAI)
  end
end
