defmodule Subscore.Kernel.LLM.ModelRouter do
  @moduledoc """
  Routes LLM task requests to appropriate providers and models.

  Supports two routing profiles controlled by `:model_routing_profile` config:

  - `:safe` (default) — Claude-only via direct Anthropic API. Used for demo/GCP.
  - `:explore` — Multi-model via OpenRouter. Distributes tasks across Claude,
    Gemini, GPT-4o, DeepSeek for best-model-per-task selection. Used for dev/Fly.io.

  If `:explore` is set but `openrouter_api_key` is not configured, auto-downgrades
  to `:safe` to prevent runtime failures.

  Returns `{provider_module, model, max_tokens}`.
  """

  alias Subscore.Kernel.LLM.Providers.Claude
  alias Subscore.Kernel.LLM.Providers.OpenRouter

  @type route_result :: {module(), String.t(), pos_integer()}

  # ── Safe Profile (Claude-only, direct API) ──

  @safe_routes %{
    {:classification, :any} => {Claude, "claude-sonnet-4-6", 2048},
    {:risk_assessment, :high} => {Claude, "claude-opus-4-6", 2048},
    {:risk_assessment, :any} => {Claude, "claude-sonnet-4-6", 2048},
    {:negotiation, :high} => {Claude, "claude-opus-4-6", 4096},
    {:negotiation, :any} => {Claude, "claude-sonnet-4-6", 4096},
    {:summarization, :any} => {Claude, "claude-sonnet-4-6", 4096},
    {:conversation, :any} => {Claude, "claude-sonnet-4-6", 4096},
    {:generation, :any} => {Claude, "claude-opus-4-6", 8192}
  }

  # ── Explore Profile (multi-model via OpenRouter) ──

  @explore_routes %{
    {:classification, :any} => {OpenRouter, "google/gemini-2.5-flash", 2048},
    {:risk_assessment, :high} => {OpenRouter, "anthropic/claude-opus-4", 2048},
    {:risk_assessment, :any} => {OpenRouter, "google/gemini-2.5-pro", 2048},
    {:negotiation, :high} => {OpenRouter, "anthropic/claude-opus-4", 4096},
    {:negotiation, :any} => {OpenRouter, "deepseek/deepseek-r1", 4096},
    {:summarization, :any} => {OpenRouter, "google/gemini-2.5-flash", 4096},
    {:conversation, :any} => {OpenRouter, "openai/gpt-4o", 4096},
    {:generation, :any} => {OpenRouter, "anthropic/claude-opus-4", 8192}
  }

  @fallback {Claude, "claude-sonnet-4-6", 2048}

  @doc """
  Select provider, model, and max_tokens for a given task context.

  Returns `{provider_module, model, max_tokens}`.
  """
  @spec route(map()) :: route_result()
  def route(%{type: type} = context) do
    complexity = Map.get(context, :complexity, :any)
    routes = active_routes()

    case Map.get(routes, {type, complexity}) || Map.get(routes, {type, :any}) do
      nil -> @fallback
      route -> route
    end
  end

  def route(_), do: @fallback

  @doc "Returns the currently active routing profile name."
  @spec active_profile() :: :safe | :explore
  def active_profile do
    profile = Application.get_env(:subscore, :model_routing_profile, :safe)
    openrouter_key = Application.get_env(:subscore, :openrouter_api_key, "not-set")

    if profile == :explore and openrouter_key != "not-set" do
      :explore
    else
      :safe
    end
  end

  defp active_routes do
    case active_profile() do
      :explore -> @explore_routes
      :safe -> @safe_routes
    end
  end
end
