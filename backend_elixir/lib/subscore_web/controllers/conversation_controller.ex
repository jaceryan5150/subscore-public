defmodule SubscoreWeb.ConversationController do
  @moduledoc """
  Handles conversation chat requests.

  POST /api/conversation/chat accepts a user message, assembles
  grounded context via ContextBuilder, sends to Claude via LLM Gateway.
  """
  use SubscoreWeb, :controller

  require Logger

  alias Subscore.Intelligence.ContextBuilder
  alias Subscore.Intelligence.SignalCollector
  alias Subscore.Kernel.LLM.Gateway

  @doc "Process a chat message with grounded organizational context."
  @spec chat(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def chat(conn, %{"message" => message}) when is_binary(message) and message != "" do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    with {:ok, context} <- ContextBuilder.build(org_id),
         {:ok, result} <- call_llm(context, message) do
      # Record as behavioral signal
      SignalCollector.record(%{
        organization_id: org_id,
        user_id: user_id,
        signal_type: "question_asked",
        entity_type: "conversation",
        entity_id: Ecto.UUID.generate(),
        value: %{message_length: String.length(message)}
      })

      json(conn, %{response: result.content})
    else
      {:error, reason} ->
        Logger.error("Conversation failed for org #{org_id}: #{inspect(reason)}")

        conn
        |> put_status(500)
        |> json(%{error: "Failed to generate response"})
    end
  end

  def chat(conn, _params) do
    conn
    |> put_status(400)
    |> json(%{error: "message is required"})
  end

  @spec call_llm(map(), String.t()) :: {:ok, map()} | {:error, term()}
  defp call_llm(context, user_message) do
    Gateway.complete(
      %{type: :conversation, complexity: :medium},
      %{system_prompt: context.system_prompt, user_prompt: user_message},
      cache: false
    )
  end
end
