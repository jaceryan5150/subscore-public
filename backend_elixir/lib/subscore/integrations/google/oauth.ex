defmodule Subscore.Integrations.Google.OAuth do
  @moduledoc """
  Shared Google OAuth2 utilities.

  Builds authorization URLs and exchanges authorization codes for tokens.
  The OAuthManager handles token refresh separately.
  """

  @authorize_url "https://accounts.google.com/o/oauth2/v2/auth"
  @token_url "https://oauth2.googleapis.com/token"

  @doc "Build the Google OAuth2 authorization URL."
  @spec authorize_url(String.t(), [String.t()]) :: String.t()
  def authorize_url(connection_id, scopes) do
    config = config()

    params =
      URI.encode_query(%{
        client_id: config[:client_id],
        redirect_uri: config[:redirect_uri],
        response_type: "code",
        scope: Enum.join(scopes, " "),
        access_type: "offline",
        prompt: "consent",
        state: connection_id
      })

    "#{@authorize_url}?#{params}"
  end

  @doc "Exchange an authorization code for access and refresh tokens."
  @spec exchange_code(String.t()) :: {:ok, map()} | {:error, term()}
  def exchange_code(code) do
    config = config()

    Req.post(@token_url,
      form: [
        code: code,
        client_id: config[:client_id],
        client_secret: config[:client_secret],
        redirect_uri: config[:redirect_uri],
        grant_type: "authorization_code"
      ]
    )
    |> handle_response()
  end

  defp handle_response({:ok, %{status: 200, body: body}}) when is_map(body), do: {:ok, body}

  defp handle_response({:ok, %{status: status, body: body}}),
    do: {:error, {:token_exchange_failed, status, body}}

  defp handle_response({:error, reason}), do: {:error, {:request_failed, reason}}

  defp config, do: Application.get_env(:subscore, :google_oauth, [])
end
