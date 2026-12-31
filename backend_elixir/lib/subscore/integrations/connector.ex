defmodule Subscore.Integrations.Connector do
  @moduledoc """
  Behaviour for external data source connectors.

  Each connector normalizes provider-specific data into signals
  that flow through EventBus.persist_and_broadcast as SubstrateEvents.
  Connectors handle full syncs (first connect), incremental syncs
  (delta updates via provider-specific cursors), and optionally
  webhook ingestion for push-based events.
  """

  @type signal :: %{
          type: String.t(),
          source: String.t(),
          entity_type: String.t(),
          entity_id: String.t(),
          data: map(),
          occurred_at: DateTime.t()
        }

  @type sync_result ::
          {:ok, [signal()], cursor :: map()}
          | {:error, term()}

  @doc "Provider identifier (e.g., \"google\", \"quickbooks\", \"bluebeam\")."
  @callback provider_name() :: String.t()

  @doc "OAuth scopes required for this connector."
  @callback required_scopes() :: [String.t()]

  @doc "Resource types this connector syncs (e.g., [\"emails\", \"events\", \"files\"])."
  @callback resource_types() :: [String.t()]

  @doc "Full sync from scratch — used on first connect."
  @callback full_sync(connection :: map(), resource_type :: String.t()) :: sync_result()

  @doc "Incremental sync using cursor from previous sync."
  @callback incremental_sync(connection :: map(), sync_state :: map()) :: sync_result()

  @doc "Process an incoming webhook payload."
  @callback handle_webhook(payload :: map(), headers :: map()) ::
              {:ok, [signal()]} | {:error, term()}

  @doc """
  Verify the webhook signature for an incoming request.

  Receives the raw request body (binary) and all request headers (string-keyed map).
  The connector is responsible for extracting its provider-specific signature header
  and verifying the HMAC or other signature scheme.

  Returns `:ok` if valid, `{:error, :invalid_signature}` if verification fails.
  """
  @callback verify_webhook_signature(raw_body :: binary(), headers :: map()) ::
              :ok | {:error, :invalid_signature | :expired | term()}

  @optional_callbacks [handle_webhook: 2, verify_webhook_signature: 2]

  @connectors %{
    "google" => Subscore.Integrations.Google.Connector,
    "quickbooks" => Subscore.Integrations.QuickBooks.Connector,
    "bluebeam" => Subscore.Integrations.Bluebeam.Connector
  }

  # Static provider catalog — describes what each provider offers.
  # Kept here to co-locate with the module registry so they stay in sync.
  @provider_catalog [
    %{
      provider: "google",
      display_name: "Google Workspace",
      description: "Sync Gmail, Calendar, and Drive with your intelligence layer",
      required_scopes: [
        "https://www.googleapis.com/auth/gmail.readonly",
        "https://www.googleapis.com/auth/calendar.readonly",
        "https://www.googleapis.com/auth/drive.metadata.readonly"
      ],
      resource_types: ["emails", "calendar_events", "drive_files"]
    },
    %{
      provider: "quickbooks",
      display_name: "QuickBooks",
      description: "Sync invoices, payments, estimates, and customers for financial intelligence",
      required_scopes: ["com.intuit.quickbooks.accounting"],
      resource_types: ["invoices", "payments", "estimates", "customers", "vendors"]
    },
    %{
      provider: "bluebeam",
      display_name: "Bluebeam Studio",
      description: "Sync markups, RFIs, and document versions from your Bluebeam sessions",
      required_scopes: ["studio.read"],
      resource_types: ["sessions", "markups", "documents"]
    }
  ]

  @doc "List all supported provider descriptions."
  @spec providers() :: [map()]
  def providers, do: @provider_catalog

  @doc "Resolve a provider string to its connector module."
  @spec connector_for(String.t()) :: {:ok, module()} | {:error, :unknown_provider}
  def connector_for(provider) do
    case Map.fetch(@connectors, provider) do
      {:ok, module} -> {:ok, module}
      :error -> {:error, :unknown_provider}
    end
  end
end
