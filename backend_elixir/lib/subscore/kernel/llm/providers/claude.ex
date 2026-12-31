defmodule Subscore.Kernel.LLM.Providers.Claude do
  @moduledoc """
  Claude API provider via Anthropic Messages API.
  """
  @behaviour Subscore.Kernel.LLM.Provider

  alias Subscore.Kernel.LLM.Provider

  @api_url "https://api.anthropic.com/v1/messages"
  @api_version "2023-06-01"
  @timeout_ms 120_000

  @impl true
  def complete(opts) do
    body = %{
      model: opts.model,
      max_tokens: opts.max_tokens,
      temperature: opts.temperature,
      system: opts.system_prompt,
      messages: [%{role: "user", content: opts.user_prompt}]
    }

    request()
    |> Req.post(json: body)
    |> handle_response()
  end

  @doc "Multi-modal completion with image input for vision-based extraction."
  @impl true
  @spec complete_vision(Provider.vision_opts()) :: Provider.result()
  def complete_vision(opts) do
    body = %{
      model: opts.model,
      max_tokens: opts.max_tokens,
      temperature: Map.get(opts, :temperature, 0.0),
      system: opts.system_prompt,
      messages: [
        %{
          role: "user",
          content: [
            %{
              type: "image",
              source: %{
                type: "base64",
                media_type: opts.image_media_type,
                data: opts.image_base64
              }
            },
            %{type: "text", text: opts.user_prompt}
          ]
        }
      ]
    }

    request()
    |> Req.post(json: body)
    |> handle_response()
  end

  defp request do
    api_key = Application.get_env(:subscore, :anthropic_api_key)

    opts = [
      url: @api_url,
      headers: [
        {"x-api-key", api_key},
        {"anthropic-version", @api_version},
        {"content-type", "application/json"}
      ],
      receive_timeout: @timeout_ms,
      retry: :transient,
      max_retries: 2
    ]

    # In test, route to Req.Test stubs via the :plug option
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
      |> Map.get("content", [])
      |> Enum.filter(&(&1["type"] == "text"))
      |> Enum.map_join("", & &1["text"])

    usage = %{
      input_tokens: get_in(body, ["usage", "input_tokens"]) || 0,
      output_tokens: get_in(body, ["usage", "output_tokens"]) || 0
    }

    {:ok, %{content: content, usage: usage}}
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
