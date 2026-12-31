defmodule Subscore.Integrations.OAuthManager do
  @moduledoc """
  Manages OAuth token lifecycle: encryption at rest, automatic refresh,
  and provider-specific token endpoints.

  Tokens are encrypted using Plug.Crypto.MessageEncryptor with AES-256-GCM.
  The encryption key is derived from INTEGRATION_ENCRYPTION_KEY env var
  with separate salts for encryption and signing (defense in depth).
  """

  require Logger

  @refresh_threshold_seconds 300

  # --- Token Encryption ---

  @doc "Encrypt a token string for database storage."
  @spec encrypt_token(String.t()) :: binary()
  def encrypt_token(token) when is_binary(token) do
    {secret, sign_secret} = derive_keys()
    Plug.Crypto.MessageEncryptor.encrypt(token, secret, sign_secret)
  end

  @doc "Decrypt a token from database storage."
  @spec decrypt_token(binary()) :: {:ok, String.t()} | :error
  def decrypt_token(encrypted) when is_binary(encrypted) do
    {secret, sign_secret} = derive_keys()
    Plug.Crypto.MessageEncryptor.decrypt(encrypted, secret, sign_secret)
  end

  # --- Token Refresh ---

  @doc "Refresh token if expiring within 5 minutes. Returns decrypted access token."
  @spec get_valid_access_token(map()) :: {:ok, String.t()} | {:error, term()}
  def get_valid_access_token(%{oauth_token: nil}), do: {:error, :no_token}

  def get_valid_access_token(%{oauth_token: token} = connection) do
    if token_expiring?(token) do
      refresh_and_return(connection)
    else
      decrypt_token(token.access_token_encrypted)
      |> case do
        {:ok, _} = result -> result
        :error -> {:error, :decryption_failed}
      end
    end
  end

  @doc "Check if a token is expiring within the refresh threshold."
  @spec token_expiring?(map()) :: boolean()
  def token_expiring?(%{expires_at: nil}), do: false

  def token_expiring?(%{expires_at: expires_at}) do
    DateTime.diff(expires_at, DateTime.utc_now(), :second) < @refresh_threshold_seconds
  end

  # --- Provider-Specific Refresh ---

  @doc "Refresh tokens for a connection using the provider's token endpoint."
  @spec refresh_and_return(map()) :: {:ok, String.t()} | {:error, term()}
  def refresh_and_return(connection) do
    with {:ok, refresh_token} <- decrypt_refresh_token(connection.oauth_token),
         {:ok, token_data} <- request_token_refresh(connection.provider, refresh_token),
         {:ok, _updated_token} <- save_refreshed_token(connection, token_data) do
      {:ok, token_data["access_token"]}
    end
  end

  defp decrypt_refresh_token(%{refresh_token_encrypted: nil}), do: {:error, :no_refresh_token}

  defp decrypt_refresh_token(%{refresh_token_encrypted: encrypted}) do
    case decrypt_token(encrypted) do
      {:ok, _} = result -> result
      :error -> {:error, :decryption_failed}
    end
  end

  defp request_token_refresh("google", refresh_token) do
    config = Application.get_env(:subscore, :google_oauth, [])

    Req.post("https://oauth2.googleapis.com/token",
      form: [
        grant_type: "refresh_token",
        refresh_token: refresh_token,
        client_id: config[:client_id],
        client_secret: config[:client_secret]
      ]
    )
    |> handle_token_response()
  end

  defp request_token_refresh("quickbooks", refresh_token) do
    config = Application.get_env(:subscore, :quickbooks_oauth, [])

    credentials = Base.encode64("#{config[:client_id]}:#{config[:client_secret]}")

    Req.post("https://oauth.platform.intuit.com/oauth2/v1/tokens/bearer",
      headers: [{"authorization", "Basic #{credentials}"}],
      form: [
        grant_type: "refresh_token",
        refresh_token: refresh_token
      ]
    )
    |> handle_token_response()
  end

  defp request_token_refresh(provider, _refresh_token) do
    {:error, {:unsupported_provider, provider}}
  end

  defp handle_token_response({:ok, %{status: 200, body: body}}) when is_map(body) do
    {:ok, body}
  end

  defp handle_token_response({:ok, %{status: status, body: body}}) do
    Logger.warning("Token refresh failed with status #{status}")
    {:error, {:refresh_failed, status, body}}
  end

  defp handle_token_response({:error, reason}) do
    Logger.warning("Token refresh request failed: #{inspect(reason)}")
    {:error, {:request_failed, reason}}
  end

  defp save_refreshed_token(connection, token_data) do
    attrs = %{
      access_token_encrypted: encrypt_token(token_data["access_token"]),
      expires_at: token_expires_at(token_data["expires_in"])
    }

    # Update refresh token if a new one was provided
    attrs =
      if new_refresh = token_data["refresh_token"] do
        Map.put(attrs, :refresh_token_encrypted, encrypt_token(new_refresh))
      else
        attrs
      end

    Subscore.Integrations.update_oauth_token(connection.oauth_token, attrs)
  end

  defp token_expires_at(nil), do: nil

  defp token_expires_at(expires_in) when is_integer(expires_in) do
    DateTime.utc_now() |> DateTime.add(expires_in, :second)
  end

  # --- Key Derivation ---

  # Keys are derived once and cached to avoid repeated PBKDF2 work on every
  # encrypt/decrypt call. :persistent_term is safe here: keys are derived from
  # a config value that doesn't change at runtime.
  defp derive_keys do
    case :persistent_term.get({__MODULE__, :keys}, nil) do
      nil ->
        base_key = Application.fetch_env!(:subscore, :integration_encryption_key)
        secret = Plug.Crypto.KeyGenerator.generate(base_key, "encrypt", length: 32)
        sign_secret = Plug.Crypto.KeyGenerator.generate(base_key, "sign", length: 32)
        keys = {secret, sign_secret}
        :persistent_term.put({__MODULE__, :keys}, keys)
        keys

      keys ->
        keys
    end
  end
end
