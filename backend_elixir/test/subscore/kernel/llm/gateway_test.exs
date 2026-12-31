defmodule Subscore.Kernel.LLM.GatewayTest do
  use ExUnit.Case, async: false

  alias Subscore.Kernel.LLM.Gateway
  alias Subscore.Kernel.LLM.Providers.Mock

  setup do
    Mock.clear_response()
    on_exit(fn -> Mock.clear_response() end)
    :ok
  end

  test "gateway is running under kernel supervisor" do
    assert Process.whereis(Gateway) |> is_pid()
  end

  test "complete/2 routes to provider and returns result" do
    Mock.set_response(
      {:ok, %{content: "classified as indemnity", usage: %{input_tokens: 50, output_tokens: 20}}}
    )

    task = %{type: :classification, complexity: :medium, organization_id: "test-org"}

    prompt = %{
      system_prompt: "Classify this clause.",
      user_prompt: "The contractor shall indemnify..."
    }

    assert {:ok, %{content: "classified as indemnity", usage: usage}} =
             Gateway.complete(task, prompt)

    assert usage.input_tokens == 50
  end

  test "complete/2 caches identical requests" do
    call_count = :counters.new(1, [:atomics])

    Mock.set_response(fn _opts ->
      :counters.add(call_count, 1, 1)
      {:ok, %{content: "cached response", usage: %{input_tokens: 10, output_tokens: 5}}}
    end)

    task = %{type: :classification, organization_id: "cache-test"}
    prompt = %{system_prompt: "test", user_prompt: "identical request for caching"}

    assert {:ok, %{content: "cached response"}} = Gateway.complete(task, prompt)
    assert {:ok, %{content: "cached response"}} = Gateway.complete(task, prompt)

    # Provider should only be called once due to caching
    assert :counters.get(call_count, 1) == 1
  end

  test "complete/2 bypasses cache with cache: false" do
    call_count = :counters.new(1, [:atomics])

    Mock.set_response(fn _opts ->
      :counters.add(call_count, 1, 1)
      {:ok, %{content: "fresh", usage: %{input_tokens: 10, output_tokens: 5}}}
    end)

    task = %{type: :classification, organization_id: "no-cache-test"}
    prompt = %{system_prompt: "test", user_prompt: "no cache request"}

    assert {:ok, _} = Gateway.complete(task, prompt, cache: false)
    assert {:ok, _} = Gateway.complete(task, prompt, cache: false)

    assert :counters.get(call_count, 1) == 2
  end

  test "complete/2 tracks usage per organization" do
    Mock.set_response({:ok, %{content: "result", usage: %{input_tokens: 100, output_tokens: 50}}})

    task = %{type: :classification, organization_id: "usage-org"}
    prompt = %{system_prompt: "test", user_prompt: "usage tracking test"}

    Gateway.complete(task, prompt, cache: false)

    usage = Gateway.get_usage("usage-org")
    assert usage.input_tokens == 100
    assert usage.output_tokens == 50
    assert usage.calls == 1
  end

  test "model router returns 3-tuple with provider for classification" do
    alias Subscore.Kernel.LLM.ModelRouter
    assert {_provider, _model, _max_tokens} = ModelRouter.route(%{type: :classification})
  end

  test "model router returns 3-tuple with provider for high-complexity risk assessment" do
    alias Subscore.Kernel.LLM.ModelRouter

    assert {_provider, _model, _max_tokens} =
             ModelRouter.route(%{type: :risk_assessment, complexity: :high})
  end

  test "model router safe profile uses Claude provider" do
    alias Subscore.Kernel.LLM.ModelRouter
    alias Subscore.Kernel.LLM.Providers.Claude

    # Default profile is :safe
    assert {Claude, "claude-sonnet-4-6", _} = ModelRouter.route(%{type: :classification})

    assert {Claude, "claude-opus-4-6", _} =
             ModelRouter.route(%{type: :risk_assessment, complexity: :high})
  end

  describe "complete_vision/3" do
    test "routes vision request and returns result" do
      Mock.set_response(
        {:ok,
         %{
           content: "FIRST FLOOR PLAN\nSCALE: 1/4\" = 1'-0\"",
           usage: %{input_tokens: 500, output_tokens: 50}
         }}
      )

      task_context = %{type: :vision, organization_id: Ecto.UUID.generate()}

      prompt_opts = %{
        system_prompt: "Extract text from this page.",
        user_prompt: "What text is visible?",
        image_base64: "iVBORw0KGgo=",
        image_media_type: "image/png"
      }

      assert {:ok, %{content: content}} = Gateway.complete_vision(task_context, prompt_opts)
      assert content =~ "FIRST FLOOR PLAN"
    end

    test "returns error when provider fails" do
      Mock.set_response({:error, :timeout})

      task_context = %{type: :vision, organization_id: Ecto.UUID.generate()}

      prompt_opts = %{
        system_prompt: "Extract text.",
        user_prompt: "Extract.",
        image_base64: "iVBORw0KGgo=",
        image_media_type: "image/png"
      }

      assert {:error, :timeout} = Gateway.complete_vision(task_context, prompt_opts)
    end

    test "tracks usage for vision requests" do
      org_id = "vision-usage-org-#{System.unique_integer([:positive])}"

      Mock.set_response(
        {:ok, %{content: "drawing text", usage: %{input_tokens: 800, output_tokens: 100}}}
      )

      task_context = %{type: :vision, organization_id: org_id}

      prompt_opts = %{
        system_prompt: "Extract text.",
        user_prompt: "Extract.",
        image_base64: "iVBORw0KGgo=",
        image_media_type: "image/png"
      }

      Gateway.complete_vision(task_context, prompt_opts)

      usage = Gateway.get_usage(org_id)
      assert usage.input_tokens == 800
      assert usage.output_tokens == 100
      assert usage.calls == 1
    end
  end
end
