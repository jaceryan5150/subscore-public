defmodule Subscore.Kernel.LLM.ClaudeProviderTest do
  use ExUnit.Case, async: true

  alias Subscore.Kernel.LLM.Providers.Claude

  @opts %{
    system_prompt: "You are a test assistant.",
    user_prompt: "Say hello.",
    model: "claude-sonnet-4-6",
    max_tokens: 1024,
    temperature: 0.0
  }

  test "complete/1 builds correct request and parses response" do
    Req.Test.stub(Claude, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(body)
      assert decoded["model"] == "claude-sonnet-4-6"
      assert decoded["max_tokens"] == 1024
      assert decoded["system"] == "You are a test assistant."

      Req.Test.json(conn, %{
        "content" => [%{"type" => "text", "text" => "test response"}],
        "usage" => %{"input_tokens" => 10, "output_tokens" => 5}
      })
    end)

    assert {:ok, %{content: "test response", usage: usage}} = Claude.complete(@opts)
    assert usage.input_tokens == 10
    assert usage.output_tokens == 5
  end

  test "complete/1 returns error on non-200 status" do
    Req.Test.stub(Claude, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(429, Jason.encode!(%{"error" => %{"message" => "Rate limited"}}))
    end)

    assert {:error, {:api_error, 429, _body}} = Claude.complete(@opts)
  end

  test "complete/1 concatenates multiple text blocks" do
    Req.Test.stub(Claude, fn conn ->
      Req.Test.json(conn, %{
        "content" => [
          %{"type" => "text", "text" => "Part 1. "},
          %{"type" => "text", "text" => "Part 2."}
        ],
        "usage" => %{"input_tokens" => 20, "output_tokens" => 10}
      })
    end)

    assert {:ok, %{content: "Part 1. Part 2."}} = Claude.complete(@opts)
  end

  describe "complete_vision/1" do
    @vision_opts %{
      system_prompt: "Extract text from images.",
      user_prompt: "What text is in this image?",
      model: "claude-sonnet-4-20250514",
      max_tokens: 4096,
      temperature: 0.0,
      image_base64: "iVBORw0KGgo=",
      image_media_type: "image/png"
    }

    test "builds multi-modal request with image content block and parses response" do
      Req.Test.stub(Claude, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)

        assert decoded["model"] == "claude-sonnet-4-20250514"
        assert decoded["max_tokens"] == 4096
        assert decoded["system"] == "Extract text from images."

        [message] = decoded["messages"]
        assert message["role"] == "user"
        [image_block, text_block] = message["content"]

        assert image_block["type"] == "image"
        assert image_block["source"]["type"] == "base64"
        assert image_block["source"]["media_type"] == "image/png"
        assert image_block["source"]["data"] == "iVBORw0KGgo="

        assert text_block["type"] == "text"
        assert text_block["text"] == "What text is in this image?"

        Req.Test.json(conn, %{
          "content" => [%{"type" => "text", "text" => "ACME Corp - Invoice #1234"}],
          "usage" => %{"input_tokens" => 500, "output_tokens" => 25}
        })
      end)

      assert {:ok, %{content: "ACME Corp - Invoice #1234", usage: usage}} =
               Claude.complete_vision(@vision_opts)

      assert usage.input_tokens == 500
      assert usage.output_tokens == 25
    end

    test "returns error on non-200 status" do
      Req.Test.stub(Claude, fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(400, Jason.encode!(%{"error" => %{"message" => "Invalid image"}}))
      end)

      assert {:error, {:api_error, 400, _body}} = Claude.complete_vision(@vision_opts)
    end

    test "defaults temperature to 0.0 when not provided" do
      opts = Map.delete(@vision_opts, :temperature)

      Req.Test.stub(Claude, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(body)
        assert decoded["temperature"] == 0.0

        Req.Test.json(conn, %{
          "content" => [%{"type" => "text", "text" => "response"}],
          "usage" => %{"input_tokens" => 10, "output_tokens" => 5}
        })
      end)

      assert {:ok, _} = Claude.complete_vision(opts)
    end
  end
end
