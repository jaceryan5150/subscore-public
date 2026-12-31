defmodule SubscoreWeb.IntegrationController do
  @moduledoc """
  REST endpoints for managing integration connections.

  All routes are authenticated and scoped to the current organization.
  """
  use SubscoreWeb, :controller

  import SubscoreWeb.ErrorHelpers, only: [format_errors: 1]

  require Logger

  alias Subscore.Integrations

  alias Subscore.Integrations.{
    Connector,
    IntegrationConnection,
    OAuthManager,
    SyncEngine,
    SyncSupervisor
  }

  @doc "List all supported integration providers and their capabilities."
  def providers(conn, _params) do
    json(conn, %{providers: Connector.providers()})
  end

  @doc "List all integration connections for the current organization."
  def index(conn, _params) do
    org_id = conn.assigns.organization_id
    connections = Integrations.list_connections(org_id)

    json(conn, %{
      connections:
        Enum.map(connections, fn c ->
          %{
            id: c.id,
            provider: c.provider,
            status: c.status,
            scopes: c.scopes,
            last_synced_at: c.last_synced_at,
            created_at: c.inserted_at
          }
        end)
    })
  end

  @doc "Initiate a new integration connection for a provider."
  def connect(conn, %{"provider" => provider} = params) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    attrs =
      %{
        provider: provider,
        organization_id: org_id,
        connected_by_user_id: user_id,
        status: "pending"
      }
      |> maybe_add_scopes(params)

    case Integrations.create_connection(attrs) do
      {:ok, connection} ->
        oauth_url = build_oauth_url(connection.id, provider)

        conn
        |> put_status(:created)
        |> json(%{
          connection: %{
            id: connection.id,
            provider: connection.provider,
            status: connection.status
          },
          oauth_url: oauth_url
        })

      {:error, changeset} ->
        conn |> put_status(:unprocessable_entity) |> json(%{errors: format_errors(changeset)})
    end
  end

  @doc "Disconnect an integration and stop its sync engine."
  def disconnect(conn, %{"connection_id" => connection_id}) do
    org_id = conn.assigns.organization_id

    case Integrations.get_connection(org_id, connection_id) do
      nil ->
        conn |> put_status(:not_found) |> json(%{error: "Connection not found"})

      connection ->
        SyncSupervisor.stop_child(connection_id)

        case Integrations.disconnect(connection) do
          {:ok, _connection} ->
            json(conn, %{status: "disconnected"})

          {:error, _changeset} ->
            conn |> put_status(:internal_server_error) |> json(%{error: "Failed to disconnect"})
        end
    end
  end

  @doc "Get sync status for a connection."
  def status(conn, %{"connection_id" => connection_id}) do
    org_id = conn.assigns.organization_id

    case Integrations.get_connection(org_id, connection_id) do
      nil ->
        conn |> put_status(:not_found) |> json(%{error: "Connection not found"})

      connection ->
        sync_states = Integrations.list_sync_states(connection_id)

        engine_status =
          case SyncEngine.get_status(connection_id) do
            {:ok, status} -> status
            {:error, :not_running} -> %{status: "not_running"}
          end

        json(conn, %{
          connection: %{
            id: connection.id,
            provider: connection.provider,
            status: connection.status,
            last_synced_at: connection.last_synced_at
          },
          engine: engine_status,
          sync_states:
            Enum.map(sync_states, fn s ->
              %{
                resource_type: s.resource_type,
                status: s.status,
                last_sync_at: s.last_sync_at,
                sync_count: s.sync_count,
                error_info: s.error_info
              }
            end)
        })
    end
  end

  # 10 manual sync triggers per minute per (org + connection)
  @sync_rate_limit_ms 60_000
  @sync_rate_limit_count 10

  @doc "Trigger an immediate sync for a connection."
  def trigger_sync(conn, %{"connection_id" => connection_id}) do
    org_id = conn.assigns.organization_id

    with :ok <-
           check_rate_limit(
             "sync:#{org_id}:#{connection_id}",
             @sync_rate_limit_ms,
             @sync_rate_limit_count
           ),
         connection when not is_nil(connection) <-
           Integrations.get_connection(org_id, connection_id) do
      if connection.status != "active" do
        conn |> put_status(:unprocessable_entity) |> json(%{error: "Connection is not active"})
      else
        case SyncSupervisor.ensure_started(connection_id, org_id) do
          {:ok, _pid} ->
            SyncEngine.trigger_sync(connection_id)
            json(conn, %{status: "sync_triggered"})

          {:error, reason} ->
            Logger.error("Failed to start sync engine for #{connection_id}: #{inspect(reason)}")

            conn
            |> put_status(:internal_server_error)
            |> json(%{error: "Failed to start sync engine"})
        end
      end
    else
      {:error, :rate_limited} ->
        conn |> put_status(:too_many_requests) |> json(%{error: "rate limit exceeded"})

      nil ->
        conn |> put_status(:not_found) |> json(%{error: "Connection not found"})
    end
  end

  defp check_rate_limit(key, scale_ms, limit) do
    case Hammer.check_rate(key, scale_ms, limit) do
      {:allow, _count} -> :ok
      {:deny, _limit} -> {:error, :rate_limited}
    end
  end

  @doc "List recent signals (SubstrateEvents) for a connection, paginated."
  def signals(conn, %{"connection_id" => connection_id} = params) do
    org_id = conn.assigns.organization_id

    case Integrations.get_connection(org_id, connection_id) do
      nil ->
        conn |> put_status(:not_found) |> json(%{error: "Connection not found"})

      _connection ->
        opts = [
          page: parse_int(params["page"], 1),
          per_page: parse_int(params["per_page"], 50),
          type: params["type"],
          since: params["since"]
        ]

        result = Integrations.list_signals(org_id, connection_id, opts)

        json(conn, %{
          signals:
            Enum.map(result.signals, fn s ->
              %{
                id: s.id,
                type: s.type,
                source: s.source,
                entity_type: s.entity_type,
                entity_id: s.entity_id,
                data: s.data,
                created_at: s.created_at
              }
            end),
          meta: %{
            total: result.total,
            page: result.page,
            per_page: result.per_page
          }
        })
    end
  end

  defp parse_int(nil, default), do: default

  defp parse_int(val, default) when is_binary(val) do
    case Integer.parse(val) do
      {n, _} -> n
      :error -> default
    end
  end

  defp parse_int(val, _default) when is_integer(val), do: val

  @doc "Handle OAuth callback from provider."
  def callback(conn, %{"provider" => "google", "code" => code, "state" => connection_id}) do
    alias Subscore.Integrations.Google.OAuth, as: GoogleOAuth

    with {:ok, token_data} <- GoogleOAuth.exchange_code(code),
         connection when not is_nil(connection) <-
           Subscore.Repo.get(IntegrationConnection, connection_id),
         {:ok, _token} <-
           Integrations.upsert_oauth_token(%{
             connection_id: connection_id,
             access_token_encrypted: OAuthManager.encrypt_token(token_data["access_token"]),
             refresh_token_encrypted:
               token_data["refresh_token"] &&
                 OAuthManager.encrypt_token(token_data["refresh_token"]),
             token_type: token_data["token_type"] || "Bearer",
             expires_at: token_expires_at(token_data["expires_in"]),
             scopes: String.split(token_data["scope"] || "", " ")
           }),
         {:ok, _} <-
           Integrations.update_connection(connection, %{
             status: "active",
             scopes: String.split(token_data["scope"] || "", " ")
           }) do
      # Start sync engine for the new connection
      SyncSupervisor.ensure_started(connection_id, connection.organization_id)

      # Redirect back to frontend integrations page
      frontend_url = Application.get_env(:subscore, :frontend_url, "http://localhost:3000")

      redirect(conn,
        external: "#{frontend_url}/settings/integrations?connected=#{connection.provider}"
      )
    else
      {:error, reason} ->
        Logger.warning("OAuth callback failed for #{connection_id}: #{inspect(reason)}")
        frontend_url = Application.get_env(:subscore, :frontend_url, "http://localhost:3000")
        redirect(conn, external: "#{frontend_url}/settings/integrations?error=oauth_failed")

      nil ->
        frontend_url = Application.get_env(:subscore, :frontend_url, "http://localhost:3000")

        redirect(conn,
          external: "#{frontend_url}/settings/integrations?error=connection_not_found"
        )
    end
  end

  def callback(conn, %{"error" => error}) do
    frontend_url = Application.get_env(:subscore, :frontend_url, "http://localhost:3000")
    redirect(conn, external: "#{frontend_url}/settings/integrations?error=#{error}")
  end

  defp token_expires_at(nil), do: nil

  defp token_expires_at(expires_in) when is_integer(expires_in) do
    DateTime.utc_now() |> DateTime.add(expires_in, :second)
  end

  # Build OAuth URL for providers that use OAuth flow.
  # Returns nil for providers that use API keys (e.g., bluebeam).
  defp build_oauth_url(connection_id, "google") do
    provider_info =
      Connector.providers()
      |> Enum.find(fn p -> p.provider == "google" end)

    scopes = if provider_info, do: provider_info.required_scopes, else: []

    Subscore.Integrations.Google.OAuth.authorize_url(connection_id, scopes)
  end

  defp build_oauth_url(_connection_id, _provider), do: nil

  defp maybe_add_scopes(attrs, %{"scopes" => scopes}) when is_list(scopes),
    do: Map.put(attrs, :scopes, scopes)

  defp maybe_add_scopes(attrs, _params), do: attrs
end
