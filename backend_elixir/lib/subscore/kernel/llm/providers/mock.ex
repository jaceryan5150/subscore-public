defmodule Subscore.Kernel.LLM.Providers.Mock do
  @moduledoc """
  Mock LLM provider for testing. Returns configurable responses
  stored in an ETS table (visible across processes, e.g. from GenServer).
  """
  @behaviour Subscore.Kernel.LLM.Provider

  alias Subscore.Kernel.LLM.Provider

  @table :mock_llm_responses

  @impl true
  def complete(opts) do
    ensure_table()

    case :ets.lookup(@table, :response) do
      [{:response, fun}] when is_function(fun, 1) -> fun.(opts)
      [{:response, response}] -> response
      [] -> {:ok, default_response()}
    end
  end

  @doc "Mock vision completion — delegates to same ETS response store."
  @impl true
  @spec complete_vision(Provider.vision_opts()) :: Provider.result()
  def complete_vision(opts) do
    complete(opts)
  end

  @doc """
  Set a mock response. Can be:
  - `{:ok, %{content: ..., usage: ...}}` — literal response
  - `{:error, reason}` — literal error
  - `fn opts -> ... end` — 1-arity function receiving completion opts
  """
  def set_response(response) do
    ensure_table()
    :ets.insert(@table, {:response, response})
  end

  @doc "Clear any mock response, reverting to default."
  def clear_response do
    ensure_table()
    :ets.delete(@table, :response)
  end

  defp ensure_table do
    case :ets.whereis(@table) do
      :undefined -> :ets.new(@table, [:set, :public, :named_table])
      _ref -> :ok
    end
  end

  defp default_response do
    %{content: "Mock LLM response", usage: %{input_tokens: 10, output_tokens: 5}}
  end
end
