defmodule SubscoreWeb.WebhookController do
  @moduledoc """
  Handles incoming webhooks from integration providers.

  Each provider has a unique signature verification method.
  Webhooks are verified before processing to prevent tampering
  and replay attacks.
  """
  use SubscoreWeb, :controller

  require Logger

  alias Subscore.Integrations
  alias Subscore.Integrations.Connector
  alias Subscore.Kernel.EventBus

  # 100 requests per minute per connection_id
  @webhook_rate_limit_ms 60_000
  @webhook_rate_limit_count 100

  @doc "Process an incoming webhook from an integration provider."
  def handle(conn, %{"provider" => provider, "connection_id" => connection_id}) do
    with :ok <-
           check_rate_limit(
             "webhook:#{connection_id}",
             @webhook_rate_limit_ms,
             @webhook_rate_limit_count
           ),
         {:ok, connection} <- Integrations.get_active_connection(connection_id),
         :ok <- verify_provider_match(connection, provider),
         :ok <- verify_signature(conn, connection),
         {:ok, signals} <- process_webhook(conn, connection) do
      # Feed signals into EventBus
      Enum.each(signals, fn signal ->
        EventBus.persist_and_broadcast(connection.organization_id, "integration", signal)
      end)

      json(conn, %{status: "ok", signals_processed: length(signals)})
    else
      {:error, :rate_limited} ->
        conn |> put_status(:too_many_requests) |> json(%{error: "rate limit exceeded"})

      {:error, :not_found} ->
        conn |> put_status(:not_found) |> json(%{error: "connection not found"})

      {:error, :provider_mismatch} ->
        conn |> put_status(:bad_request) |> json(%{error: "provider mismatch"})

      {:error, :invalid_signature} ->
        conn |> put_status(:unauthorized) |> json(%{error: "invalid webhook signature"})

      {:error, :no_signature_verification} ->
        Logger.warning(
          "Webhook rejected: #{connection_id} provider has no signature verification"
        )

        conn
        |> put_status(:not_implemented)
        |> json(%{error: "provider does not support signature verification"})

      {:error, :no_webhook_handler} ->
        conn |> put_status(:bad_request) |> json(%{error: "provider does not support webhooks"})

      {:error, reason} ->
        Logger.warning("Webhook processing failed for #{connection_id}: #{inspect(reason)}")
        conn |> put_status(:unprocessable_entity) |> json(%{error: "processing failed"})
    end
  end

  defp check_rate_limit(key, scale_ms, limit) do
    case Hammer.check_rate(key, scale_ms, limit) do
      {:allow, _count} -> :ok
      {:deny, _limit} -> {:error, :rate_limited}
    end
  end

  defp verify_provider_match(connection, provider) do
    if connection.provider == provider do
      :ok
    else
      {:error, :provider_mismatch}
    end
  end

  # Verifies the webhook signature using the connector's implementation.
  # If the connector does not implement verify_webhook_signature/2, the
  # webhook is rejected — fail-secure: unverified payloads are never processed.
  defp verify_signature(conn, connection) do
    case Connector.connector_for(connection.provider) do
      {:ok, module} ->
        if function_exported?(module, :verify_webhook_signature, 2) do
          raw_body = conn.private[:raw_body] || ""
          headers = Map.new(conn.req_headers)
          module.verify_webhook_signature(raw_body, headers)
        else
          {:error, :no_signature_verification}
        end

      {:error, :unknown_provider} ->
        {:error, :no_signature_verification}
    end
  end

  defp process_webhook(conn, connection) do
    case Connector.connector_for(connection.provider) do
      {:ok, module} ->
        if function_exported?(module, :handle_webhook, 2) do
          module.handle_webhook(conn.body_params, Map.new(conn.req_headers))
        else
          {:error, :no_webhook_handler}
        end

      {:error, :unknown_provider} ->
        {:error, :no_webhook_handler}
    end
  end
end
