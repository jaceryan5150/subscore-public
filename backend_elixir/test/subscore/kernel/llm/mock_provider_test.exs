defmodule Subscore.Kernel.LLM.MockProviderTest do
  use ExUnit.Case, async: false

  alias Subscore.Kernel.LLM.Providers.Mock

  setup do
    Mock.clear_response()
    :ok
  end

  describe "complete_vision/1" do
    @vision_opts %{
      system_prompt: "Extract text",
      user_prompt: "What text is in this image?",
      model: "claude-sonnet-4-20250514",
      max_tokens: 4096,
      temperature: 0.0,
      image_base64: "iVBORw0KGgo=",
      image_media_type: "image/png"
    }

    test "returns configured response" do
      Mock.set_response(
        {:ok,
         %{content: "Extracted text from image", usage: %{input_tokens: 500, output_tokens: 50}}}
      )

      assert {:ok, %{content: "Extracted text from image", usage: usage}} =
               Mock.complete_vision(@vision_opts)

      assert usage.input_tokens == 500
      assert usage.output_tokens == 50
    end

    test "returns default response when no response configured" do
      assert {:ok, %{content: "Mock LLM response", usage: usage}} =
               Mock.complete_vision(@vision_opts)

      assert usage.input_tokens == 10
      assert usage.output_tokens == 5
    end

    test "supports function-based responses" do
      Mock.set_response(fn opts ->
        {:ok,
         %{
           content: "Vision result for #{opts.image_media_type}",
           usage: %{input_tokens: 100, output_tokens: 20}
         }}
      end)

      assert {:ok, %{content: "Vision result for image/png"}} =
               Mock.complete_vision(@vision_opts)
    end

    test "returns configured error" do
      Mock.set_response({:error, :timeout})
      assert {:error, :timeout} = Mock.complete_vision(@vision_opts)
    end
  end
end
