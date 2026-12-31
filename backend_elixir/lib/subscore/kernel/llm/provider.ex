defmodule Subscore.Kernel.LLM.Provider do
  @moduledoc """
  Behaviour for LLM providers (Claude, OpenAI, Mock).

  All providers implement `complete/1` to send a prompt and return
  structured text + token usage.
  """

  @type completion_opts :: %{
          system_prompt: String.t(),
          user_prompt: String.t(),
          model: String.t(),
          max_tokens: pos_integer(),
          temperature: float()
        }

  @type vision_opts :: %{
          system_prompt: String.t(),
          user_prompt: String.t(),
          model: String.t(),
          max_tokens: pos_integer(),
          temperature: float(),
          image_base64: String.t(),
          image_media_type: String.t()
        }

  @type usage :: %{input_tokens: non_neg_integer(), output_tokens: non_neg_integer()}

  @type result :: {:ok, %{content: String.t(), usage: usage()}} | {:error, term()}

  @callback complete(completion_opts()) :: result()
  @callback complete_vision(vision_opts()) :: result()

  @optional_callbacks [complete_vision: 1]
end
