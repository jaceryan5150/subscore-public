defmodule Subscore.Integrations.QuickBooks.Connector do
  @moduledoc """
  QuickBooks connector — syncs invoices, payments, estimates, customers, and vendors.

  Implements the Connector behaviour as a facade that dispatches
  to QuickBooks Online API using CDC (Change Data Capture) for
  incremental sync and standard queries for full sync.

  QuickBooks uses OAuth2 (Intuit) with Basic auth header for token refresh.
  The realm_id (company ID) is stored in connection.config["realm_id"].
  """
  @behaviour Subscore.Integrations.Connector

  require Logger

  alias Subscore.Integrations.OAuthManager

  @base_url "https://quickbooks.api.intuit.com/v3/company"
  @cdc_max_days 30
  @minor_version "65"

  @resource_entity_map %{
    "invoices" => "Invoice",
    "payments" => "Payment",
    "estimates" => "Estimate",
    "customers" => "Customer",
    "vendors" => "Vendor"
  }

  @impl true
  def provider_name, do: "quickbooks"

  @impl true
  def required_scopes, do: ["com.intuit.quickbooks.accounting"]

  @impl true
  def resource_types, do: Map.keys(@resource_entity_map)

  @impl true
  def full_sync(connection, resource_type) do
    with {:ok, entity} <- entity_for(resource_type),
         {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         realm_id <- get_realm_id(connection),
         {:ok, entities} <- query_all(token, realm_id, entity) do
      signals = Enum.map(entities, &entity_to_signal(resource_type, &1))
      cursor = %{"last_sync_at" => DateTime.to_iso8601(DateTime.utc_now())}
      {:ok, signals, cursor}
    end
  end

  @impl true
  def incremental_sync(connection, %{resource_type: resource_type} = sync_state) do
    with {:ok, entity} <- entity_for(resource_type),
         {:ok, token} <- OAuthManager.get_valid_access_token(connection),
         realm_id <- get_realm_id(connection),
         since <- sync_since(sync_state),
         {:ok, entities} <- cdc_query(token, realm_id, entity, since) do
      signals = Enum.map(entities, &entity_to_signal(resource_type, &1))
      cursor = %{"last_sync_at" => DateTime.to_iso8601(DateTime.utc_now())}
      {:ok, signals, cursor}
    end
  end

  # --- Private ---

  defp entity_for(resource_type) do
    case Map.fetch(@resource_entity_map, resource_type) do
      {:ok, entity} -> {:ok, entity}
      :error -> {:error, {:unknown_resource_type, resource_type}}
    end
  end

  defp get_realm_id(connection) do
    get_in(connection.config, ["realm_id"]) || connection.config[:realm_id]
  end

  @doc false
  @spec query_all(String.t(), String.t(), String.t()) :: {:ok, [map()]} | {:error, term()}
  def query_all(token, realm_id, entity) do
    url =
      "#{@base_url}/#{realm_id}/query?query=#{URI.encode("SELECT * FROM #{entity}")}&minorversion=#{@minor_version}"

    case api_get(url, token) do
      {:ok, body} ->
        rows = get_in(body, ["QueryResponse", entity]) || []
        {:ok, rows}

      error ->
        error
    end
  end

  @doc false
  @spec cdc_query(String.t(), String.t(), String.t(), String.t()) ::
          {:ok, [map()]} | {:error, term()}
  def cdc_query(token, realm_id, entity, since) do
    url =
      "#{@base_url}/#{realm_id}/cdc?entities=#{entity}&changedSince=#{since}&minorversion=#{@minor_version}"

    case api_get(url, token) do
      {:ok, body} ->
        rows =
          body
          |> get_in(["CDCResponse"])
          |> List.wrap()
          |> Enum.flat_map(fn resp ->
            resp
            |> get_in(["QueryResponse"])
            |> List.wrap()
            |> Enum.flat_map(fn qr -> Map.get(qr, entity, []) end)
          end)

        {:ok, rows}

      error ->
        error
    end
  end

  defp sync_since(%{sync_cursor: %{"last_sync_at" => last}}) do
    last
  end

  defp sync_since(_) do
    DateTime.utc_now()
    |> DateTime.add(-@cdc_max_days, :day)
    |> DateTime.to_iso8601()
  end

  defp entity_to_signal(resource_type, entity) do
    %{
      type: signal_type(resource_type, entity),
      source: "sync",
      entity_type: resource_type,
      entity_id: to_string(entity["Id"]),
      data: normalize_entity(resource_type, entity),
      occurred_at: parse_datetime(entity["MetaData"]["LastUpdatedTime"]) || DateTime.utc_now()
    }
  end

  defp signal_type("invoices", _), do: "integration.qb.invoice_synced"
  defp signal_type("payments", _), do: "integration.qb.payment_synced"
  defp signal_type("estimates", _), do: "integration.qb.estimate_synced"
  defp signal_type("customers", _), do: "integration.qb.customer_synced"
  defp signal_type("vendors", _), do: "integration.qb.vendor_synced"
  defp signal_type(type, _), do: "integration.qb.#{type}_synced"

  defp normalize_entity("invoices", entity) do
    %{
      doc_number: entity["DocNumber"],
      total_amount: entity["TotalAmt"],
      balance: entity["Balance"],
      due_date: entity["DueDate"],
      customer_ref: get_in(entity, ["CustomerRef", "value"]),
      customer_name: get_in(entity, ["CustomerRef", "name"]),
      status: entity["status"] || derive_invoice_status(entity)
    }
  end

  defp normalize_entity("payments", entity) do
    %{
      total_amount: entity["TotalAmt"],
      payment_method: get_in(entity, ["PaymentMethodRef", "value"]),
      customer_ref: get_in(entity, ["CustomerRef", "value"]),
      customer_name: get_in(entity, ["CustomerRef", "name"]),
      txn_date: entity["TxnDate"]
    }
  end

  defp normalize_entity("estimates", entity) do
    %{
      doc_number: entity["DocNumber"],
      total_amount: entity["TotalAmt"],
      customer_ref: get_in(entity, ["CustomerRef", "value"]),
      customer_name: get_in(entity, ["CustomerRef", "name"]),
      expiration_date: entity["ExpirationDate"],
      txn_status: entity["TxnStatus"]
    }
  end

  defp normalize_entity("customers", entity) do
    %{
      display_name: entity["DisplayName"],
      company_name: entity["CompanyName"],
      balance: entity["Balance"],
      active: entity["Active"]
    }
  end

  defp normalize_entity("vendors", entity) do
    %{
      display_name: entity["DisplayName"],
      company_name: entity["CompanyName"],
      balance: entity["Balance"],
      active: entity["Active"]
    }
  end

  defp normalize_entity(_type, entity) do
    Map.take(entity, ["Id", "MetaData"])
  end

  defp derive_invoice_status(%{"Balance" => balance, "TotalAmt" => total})
       when is_number(balance) and is_number(total) do
    cond do
      balance == 0 -> "Paid"
      balance < total -> "Partial"
      true -> "Open"
    end
  end

  defp derive_invoice_status(_), do: "Unknown"

  defp parse_datetime(nil), do: nil

  defp parse_datetime(str) do
    case DateTime.from_iso8601(str) do
      {:ok, dt, _} -> dt
      _ -> parse_naive_datetime(str)
    end
  end

  defp parse_naive_datetime(str) do
    case NaiveDateTime.from_iso8601(str) do
      {:ok, ndt} -> DateTime.from_naive!(ndt, "Etc/UTC")
      _ -> nil
    end
  end

  defp api_get(url, token) do
    headers = [
      {"authorization", "Bearer #{token}"},
      {"accept", "application/json"}
    ]

    case Req.get(url, headers: headers) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status, body: body}} -> {:error, {:api_error, status, body}}
      {:error, reason} -> {:error, {:request_failed, reason}}
    end
  end
end
