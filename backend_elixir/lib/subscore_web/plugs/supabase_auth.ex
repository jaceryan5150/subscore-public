defmodule SubscoreWeb.Plugs.SupabaseAuth do
  @moduledoc """
  Validates Bearer tokens and assigns user context to the connection.

  Supports two token types:
  1. **Supabase JWTs** (ES256) — from Supabase Auth (Google SSO, magic links)
  2. **Guardian JWTs** (HS256) — from local login

  Extracts the Bearer token, tries Guardian first (local auth), then falls
  back to Supabase JWKS verification. On success, assigns `user_id` and
  `organization_id` to the conn. On failure, halts with 401.
  """

  import Plug.Conn
  require Logger

  alias Subscore.Auth.Guardian

  @behaviour Plug

  # Cache the JWKS key at compile time won't work — fetch at runtime and cache in ETS/process
  # For now, configure as application env from the JWKS endpoint JSON

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    with {:ok, token} <- extract_token(conn),
         {:ok, user, supabase_id} <- verify_any_token(token) do
      conn =
        conn
        |> assign(:user_id, user.id)
        |> assign(:organization_id, user.organization_id)

      # Preserve supabase_user_id assign for backward compatibility
      if supabase_id, do: assign(conn, :supabase_user_id, supabase_id), else: conn
    else
      {:error, reason} ->
        Logger.debug("Auth: rejected — #{inspect(reason)}")

        conn
        |> put_status(:unauthorized)
        |> Phoenix.Controller.json(%{error: "Unauthorized"})
        |> halt()
    end
  end

  defp extract_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] -> {:ok, String.trim(token)}
      _ -> {:error, :missing_token}
    end
  end

  # Try Guardian first (covers local login + Google SSO), then Supabase
  defp verify_any_token(token) do
    case verify_guardian(token) do
      {:ok, user} ->
        {:ok, user, nil}

      {:error, _} ->
        verify_supabase(token)
    end
  end

  defp verify_guardian(token) do
    case Guardian.resource_from_token(token) do
      {:ok, user, _claims} -> {:ok, user}
      {:error, reason} -> {:error, {:guardian_failed, reason}}
    end
  end

  defp verify_supabase(token) do
    # Supabase uses ES256 (ECDSA P-256) — verify with JWKS public key
    jwk = supabase_jwk()
    signer = Joken.Signer.create("ES256", %{"pem" => jwk_to_pem(jwk)})

    with {:ok, claims} <- Joken.verify(token, signer) do
      Logger.info("Supabase auth: token verified, sub=#{claims["sub"]}")

      with {:ok, claims} <- check_expiry(claims),
           {:ok, user} <- find_supabase_user(claims["sub"], claims) do
        Logger.info("Supabase auth: user matched id=#{user.id} email=#{user.email}")
        {:ok, user, claims["sub"]}
      else
        {:error, reason} ->
          Logger.warning("Supabase auth: post-verify failed — #{inspect(reason)}")
          {:error, {:supabase_failed, reason}}
      end
    else
      {:error, reason} ->
        Logger.warning("Supabase auth: JWT verify failed — #{inspect(reason)}")
        {:error, {:supabase_failed, reason}}
    end
  end

  defp supabase_jwk do
    # EC public key from Supabase JWKS endpoint
    # GET {SUPABASE_URL}/auth/v1/.well-known/jwks.json
    Application.get_env(:subscore, :supabase, [])
    |> Keyword.fetch!(:jwk)
  end

  defp jwk_to_pem(jwk) when is_map(jwk) do
    jwk
    |> JOSE.JWK.from_map()
    |> JOSE.JWK.to_pem()
    |> elem(1)
  end

  defp check_expiry(%{"exp" => exp} = claims) when is_integer(exp) do
    if exp > System.os_time(:second) do
      {:ok, claims}
    else
      {:error, :token_expired}
    end
  end

  defp check_expiry(claims), do: {:ok, claims}

  defp find_supabase_user(nil, _claims), do: {:error, :no_sub_claim}

  defp find_supabase_user(supabase_user_id, claims) do
    Subscore.Accounts.Provisioner.find_or_create(supabase_user_id, claims)
  end

  defp supabase_config(key) do
    Application.get_env(:subscore, :supabase, [])
    |> Keyword.fetch!(key)
  end
end
