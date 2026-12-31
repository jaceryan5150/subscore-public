defmodule Subscore.Kernel.EmbeddingClient.Mock do
  @moduledoc """
  Mock EmbeddingClient for testing.

  Returns configurable responses stored in an ETS table — same pattern
  as LLM.Providers.Mock. Responses can be static tuples or 2-arity
  functions receiving (input, opts) for assertion-based testing.

  Default response when no mock is set: 1536-dimensional zero vector
  (0.1 repeated), sufficient for pipeline tests that don't validate
  embedding content.
  """
  @behaviour Subscore.Kernel.EmbeddingClient

  @table :mock_embedding_responses

  @impl true
  @spec generate(String.t(), keyword()) :: {:ok, [float()]} | {:error, term()}
  def generate(text, opts) do
    ensure_table()

    case :ets.lookup(@table, :response) do
      [{:response, fun}] when is_function(fun, 2) -> fun.(text, opts)
      [{:response, response}] -> response
      [] -> {:ok, List.duplicate(0.1, 1536)}
    end
  end

  @impl true
  @spec generate_batch([String.t()], keyword()) :: {:ok, [[float()]]} | {:error, term()}
  def generate_batch(texts, opts) do
    ensure_table()

    case :ets.lookup(@table, :batch_response) do
      [{:batch_response, fun}] when is_function(fun, 2) -> fun.(texts, opts)
      [{:batch_response, response}] -> response
      [] -> {:ok, Enum.map(texts, fn _ -> List.duplicate(0.1, 1536) end)}
    end
  end

  @doc "Set a mock response for generate/2. Accepts a static tuple or a 2-arity function."
  @spec set_response({:ok, [float()]} | {:error, term()} | function()) :: true
  def set_response(response) do
    ensure_table()
    :ets.insert(@table, {:response, response})
  end

  @doc "Set a mock response for generate_batch/2. Accepts a static tuple or a 2-arity function."
  @spec set_batch_response({:ok, [[float()]]} | {:error, term()} | function()) :: true
  def set_batch_response(response) do
    ensure_table()
    :ets.insert(@table, {:batch_response, response})
  end

  @doc "Clear all mock responses, reverting both generate/2 and generate_batch/2 to defaults."
  @spec clear_responses() :: true
  def clear_responses do
    ensure_table()
    :ets.delete_all_objects(@table)
  end

  defp ensure_table do
    case :ets.whereis(@table) do
      :undefined -> :ets.new(@table, [:set, :public, :named_table])
      _ref -> :ok
    end
  end
end
