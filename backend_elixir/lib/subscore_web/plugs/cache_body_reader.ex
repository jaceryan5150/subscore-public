defmodule SubscoreWeb.Plugs.CacheBodyReader do
  @moduledoc """
  Custom body reader for Plug.Parsers that preserves the raw request body
  in conn.private[:raw_body] for webhook signature verification.

  Wire up in endpoint.ex via the body_reader option:

      plug Plug.Parsers,
        parsers: [:urlencoded, :multipart, :json],
        body_reader: {SubscoreWeb.Plugs.CacheBodyReader, :read_body, []},
        ...

  Webhook controllers can then access the raw body before JSON parsing:

      raw_body = conn.private[:raw_body] || ""

  This is required for HMAC signature verification — providers sign the raw
  bytes, not the parsed JSON. Without this, the signature cannot be verified
  because Plug.Parsers consumes and discards the raw body.
  """

  @spec read_body(Plug.Conn.t(), keyword()) ::
          {:ok, binary(), Plug.Conn.t()}
          | {:more, binary(), Plug.Conn.t()}
          | {:error, term()}
  def read_body(conn, opts) do
    case Plug.Conn.read_body(conn, opts) do
      {:ok, body, conn} ->
        conn = Plug.Conn.put_private(conn, :raw_body, (conn.private[:raw_body] || "") <> body)
        {:ok, body, conn}

      {:more, partial, conn} ->
        conn = Plug.Conn.put_private(conn, :raw_body, (conn.private[:raw_body] || "") <> partial)
        {:more, partial, conn}

      error ->
        error
    end
  end
end
