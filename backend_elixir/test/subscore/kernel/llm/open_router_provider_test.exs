defmodule Subscore.Kernel.LLM.Providers.OpenRouterTest do
  use ExUnit.Case, async: true

  alias Subscore.Kernel.LLM.Providers.OpenRouter

  setup do
    Req.Test.stub(OpenRouter, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      request = Jason.decode!(body)

      response = %{
        "id" => "gen-test-123",
        "model" => request["model"],
        "choices" => [
          %{
            "index" => 0,
            "message" => %{
              "role" => "assistant",
              "content" => "OpenRouter response for #{request["model"]}"
            },
            "finish_reason" => "stop"
          }
        ],
        "usage" => %{
          "prompt_tokens" => 42,
          "completion_tokens" => 15,
          "total_tokens" => 57
        }
      }

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, Jason.encode!(response))
    end)

    :ok
  end

  test "complete/1 sends OpenAI-compatible request and parses response" do
    opts = %{
      system_prompt: "You are a classifier.",
      user_prompt: "Classify this clause.",
      model: "google/gemini-2.5-flash",
      max_tokens: 2048,
      temperature: 0.0
    }

    assert {:ok, result} = OpenRouter.complete(opts)
    assert result.content == "OpenRouter response for google/gemini-2.5-flash"
    assert result.usage.input_tokens == 42
    assert result.usage.output_tokens == 15
  end

  test "complete/1 maps usage tokens correctly (prompt → input, completion → output)" do
    opts = %{
      system_prompt: "test",
      user_prompt: "test",
      model: "anthropic/claude-sonnet-4",
      max_tokens: 4096,
      temperature: 0.0
    }

    assert {:ok, %{usage: usage}} = OpenRouter.complete(opts)
    assert usage.input_tokens == 42
    assert usage.output_tokens == 15
  end

  test "complete/1 handles 429 rate limit" do
    Req.Test.stub(OpenRouter, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(429, Jason.encode!(%{"error" => "rate limited"}))
    end)

    opts = %{
      system_prompt: "test",
      user_prompt: "test",
      model: "google/gemini-2.5-flash",
      max_tokens: 2048,
      temperature: 0.0
    }

    assert {:error, {:rate_limited, _}} = OpenRouter.complete(opts)
  end

  test "complete/1 handles 500 server error" do
    Req.Test.stub(OpenRouter, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(500, Jason.encode!(%{"error" => "internal error"}))
    end)

    opts = %{
      system_prompt: "test",
      user_prompt: "test",
      model: "openai/gpt-4o",
      max_tokens: 4096,
      temperature: 0.0
    }

    assert {:error, {:api_error, 500, _}} = OpenRouter.complete(opts)
  end

  test "complete/1 handles empty choices gracefully" do
    Req.Test.stub(OpenRouter, fn conn ->
      response = %{
        "id" => "gen-empty",
        "choices" => [],
        "usage" => %{"prompt_tokens" => 10, "completion_tokens" => 0}
      }

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, Jason.encode!(response))
    end)

    opts = %{
      system_prompt: "test",
      user_prompt: "test",
      model: "google/gemini-2.5-flash",
      max_tokens: 2048,
      temperature: 0.0
    }

    assert {:ok, %{content: "", usage: _}} = OpenRouter.complete(opts)
  end
end
