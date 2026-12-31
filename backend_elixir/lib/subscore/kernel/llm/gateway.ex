defmodule Subscore.Kernel.LLM.Gateway do
  @moduledoc """
  Centralized LLM Gateway — routes requests to providers, caches results, tracks usage.

  All LLM calls go through this GenServer to ensure:
  - Model routing via ModelRouter (provider + model selection)
  - Response caching via ETS (TTL-based)
  - Usage tracking per organization
  - Automatic fallback to direct Claude API if OpenRouter fails
  """
  use GenServer

  require Logger

  alias Subscore.Kernel.LLM.ModelRouter
  alias Subscore.Kernel.LLM.Providers.Claude

  @cache_table :llm_cache
  @cache_ttl_ms :timer.minutes(10)

  # Maps OpenRouter model IDs to direct Claude model IDs for fallback
  @claude_model_map %{
    "anthropic/claude-opus-4" => "claude-opus-4-6",
    "anthropic/claude-sonnet-4" => "claude-sonnet-4-6"
  }

  # --- Client API ---

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Send a completion request through the gateway.

  `task_context` is used for model routing: `%{type: :classification, complexity: :medium}`
  `prompt_opts` must include `:system_prompt` and `:user_prompt`.

  Options:
  - `cache: false` to bypass caching
  - `model: "override"` to force a specific model
  - `temperature: 0.0` (default)
  """
  def complete(task_context, prompt_opts, opts \\ []) do
    GenServer.call(__MODULE__, {:complete, task_context, prompt_opts, opts}, :timer.minutes(3))
  end

  @doc """
  Complete a vision request with image input.

  Always routes directly to Claude provider (vision is Claude-specific).
  Skips caching — base64 images make poor cache keys.

  `task_context` is used for usage tracking: `%{type: :vision, organization_id: "org-id"}`
  `prompt_opts` must include `:system_prompt`, `:user_prompt`, `:image_base64`, and `:image_media_type`.

  Options:
  - `model: "override"` to force a specific model (default: claude-sonnet-4-20250514)
  - `max_tokens: 4096` (default)
  - `temperature: 0.0` (default)
  """
  @spec complete_vision(map(), map(), keyword()) :: Subscore.Kernel.LLM.Provider.result()
  def complete_vision(task_context, prompt_opts, opts \\ []) do
    GenServer.call(
      __MODULE__,
      {:complete_vision, task_context, prompt_opts, opts},
      :timer.minutes(3)
    )
  end

  @doc "Get usage stats for an organization."
  def get_usage(organization_id) do
    GenServer.call(__MODULE__, {:get_usage, organization_id})
  end

  # --- Server ---

  @impl true
  def init(_opts) do
    table = :ets.new(@cache_table, [:set, :public, read_concurrency: true])
    {:ok, %{cache: table, usage: %{}}}
  end

  @impl true
  def handle_call({:complete, task_context, prompt_opts, opts}, _from, state) do
    {provider, model, max_tokens} = ModelRouter.route(task_context)
    model = Keyword.get(opts, :model, model)
    temperature = Keyword.get(opts, :temperature, 0.0)

    full_opts = %{
      system_prompt: prompt_opts.system_prompt,
      user_prompt: prompt_opts.user_prompt,
      model: model,
      max_tokens: max_tokens,
      temperature: temperature
    }

    cache_key = cache_key(full_opts)
    use_cache = Keyword.get(opts, :cache, true)

    result =
      if use_cache do
        case cache_get(state.cache, cache_key) do
          {:ok, cached} -> {:ok, cached}
          :miss -> call_provider_and_cache(provider, state.cache, cache_key, full_opts)
        end
      else
        call_with_fallback(provider, full_opts)
      end

    state = track_usage(state, task_context, result)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:complete_vision, task_context, prompt_opts, opts}, _from, state) do
    # Always use Claude for vision — bypass ModelRouter
    # In test, the configured :llm_provider is Mock — use it directly
    provider = Application.get_env(:subscore, :llm_provider, Claude)
    model = Keyword.get(opts, :model, "claude-sonnet-4-20250514")

    vision_opts = %{
      system_prompt: prompt_opts.system_prompt,
      user_prompt: prompt_opts.user_prompt,
      image_base64: prompt_opts.image_base64,
      image_media_type: prompt_opts.image_media_type,
      model: model,
      max_tokens: Keyword.get(opts, :max_tokens, 4096),
      temperature: Keyword.get(opts, :temperature, 0.0)
    }

    result = provider.complete_vision(vision_opts)

    # Track usage (same pattern as regular complete)
    state = track_usage(state, task_context, result)
    {:reply, result, state}
  end

  @impl true
  def handle_call({:get_usage, org_id}, _from, state) do
    {:reply, Map.get(state.usage, org_id, %{input_tokens: 0, output_tokens: 0, calls: 0}), state}
  end

  # --- Private ---

  defp call_provider_and_cache(provider, table, key, opts) do
    case call_with_fallback(provider, opts) do
      {:ok, result} = success ->
        :ets.insert(table, {key, result, System.monotonic_time(:millisecond)})
        success

      error ->
        error
    end
  end

  defp call_with_fallback(provider, opts) do
    # In test, the configured :llm_provider is Mock — use it directly
    configured_provider = Application.get_env(:subscore, :llm_provider, Claude)

    actual_provider =
      if configured_provider != Claude do
        # Test/mock mode: always use the configured provider regardless of routing
        configured_provider
      else
        provider
      end

    case actual_provider.complete(opts) do
      {:ok, _result} = success ->
        success

      {:error, reason} when actual_provider != Claude and actual_provider == provider ->
        Logger.warning(
          "#{inspect(provider)} failed (#{inspect(reason)}), falling back to direct Claude API"
        )

        fallback_opts = translate_model_for_claude(opts)
        Claude.complete(fallback_opts)

      error ->
        error
    end
  end

  defp translate_model_for_claude(opts) do
    claude_model = Map.get(@claude_model_map, opts.model, "claude-sonnet-4-6")
    %{opts | model: claude_model}
  end

  defp cache_get(table, key) do
    case :ets.lookup(table, key) do
      [{^key, result, inserted_at}] ->
        if System.monotonic_time(:millisecond) - inserted_at < @cache_ttl_ms do
          {:ok, result}
        else
          :ets.delete(table, key)
          :miss
        end

      [] ->
        :miss
    end
  end

  defp cache_key(opts) do
    :erlang.phash2({opts.system_prompt, opts.user_prompt, opts.model})
  end

  defp track_usage(state, task_context, {:ok, %{usage: usage}}) do
    org_id = Map.get(task_context, :organization_id, "unknown")

    current = Map.get(state.usage, org_id, %{input_tokens: 0, output_tokens: 0, calls: 0})

    updated = %{
      input_tokens: current.input_tokens + usage.input_tokens,
      output_tokens: current.output_tokens + usage.output_tokens,
      calls: current.calls + 1
    }

    put_in(state, [:usage, org_id], updated)
  end

  defp track_usage(state, _task_context, _error), do: state
end
