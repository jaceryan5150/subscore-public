defmodule Subscore.Kernel.LLM.Providers.OpenRouter do
  @moduledoc """
  OpenRouter provider — unified API for Claude, Gemini, GPT-4o, DeepSeek, etc.

  Uses OpenAI-compatible chat completions endpoint. Routes through OpenRouter
  to access multiple LLM providers via a single API key.

  Requires OPENROUTER_API_KEY environment variable.
  """
  @behaviour Subscore.Kernel.LLM.Provider

  @api_url "https://openrouter.ai/api/v1/chat/completions"
  @timeout_ms 120_000

  @impl true
  def complete(opts) do
    body = %{
      model: opts.model,
      max_tokens: opts.max_tokens,
      temperature: opts.temperature,
      messages: [
        %{role: "system", content: opts.system_prompt},
        %{role: "user", content: opts.user_prompt}
      ]
    }

    request()
    |> Req.post(json: body)
    |> handle_response()
  end

  defp request do
    api_key = Application.get_env(:subscore, :openrouter_api_key)

    opts = [
      url: @api_url,
      headers: [
        {"authorization", "Bearer #{api_key}"},
        {"http-referer", "https://subscore.app"},
        {"x-title", "SubScore"},
        {"content-type", "application/json"}
      ],
      receive_timeout: @timeout_ms,
      retry: :transient,
      max_retries: 2
    ]

    opts =
      if Application.get_env(:subscore, :req_test_mode) do
        Keyword.put(opts, :plug, {Req.Test, __MODULE__})
      else
        opts
      end

    Req.new(opts)
  end

  defp handle_response({:ok, %{status: 200, body: body}}) do
    content =
      body
      |> Map.get("choices", [])
      |> List.first(%{})
      |> get_in([Access.key("message", %{}), Access.key("content", "")])

    usage = %{
      input_tokens: get_in(body, ["usage", "prompt_tokens"]) || 0,
      output_tokens: get_in(body, ["usage", "completion_tokens"]) || 0
    }

    {:ok, %{content: content || "", usage: usage}}
  end

  defp handle_response({:ok, %{status: 429, body: body}}) do
    {:error, {:rate_limited, body}}
  end

  defp handle_response({:ok, %{status: status, body: body}}) do
    {:error, {:api_error, status, body}}
  end

  defp handle_response({:error, %Req.TransportError{reason: :timeout}}) do
    {:error, :timeout}
  end

  defp handle_response({:error, reason}) do
    {:error, {:request_failed, reason}}
  end
end
