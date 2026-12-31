import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/subscore start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :subscore, SubscoreWeb.Endpoint, server: true
end

config :subscore, SubscoreWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# Database connection — shared Neon PostgreSQL for dev, test, and prod
# Uses unpooled connection when available (required for Ecto Sandbox in tests,
# and avoids PgBouncer binary protocol issues in dev)
if config_env() in [:dev, :test, :prod] do
  database_url =
    System.get_env("DATABASE_URL_UNPOOLED") || System.get_env("DATABASE_URL")

  if database_url do
    config :subscore, Subscore.Repo,
      url: database_url,
      pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
      ssl: [verify: :verify_none]
  end
end

# LLM API keys — available in all environments
if api_key = System.get_env("ANTHROPIC_API_KEY") do
  config :subscore, :anthropic_api_key, api_key
end

if api_key = System.get_env("OPENAI_API_KEY") do
  config :subscore, :openai_api_key, api_key
end

if api_key = System.get_env("OPENROUTER_API_KEY") do
  config :subscore, :openrouter_api_key, api_key
end

# Model routing profile: "safe" (Claude-only) or "explore" (multi-model via OpenRouter)
if profile = System.get_env("MODEL_ROUTING_PROFILE") do
  config :subscore, :model_routing_profile, String.to_atom(profile)
end

# Integration encryption key for OAuth tokens at rest
if encryption_key = System.get_env("INTEGRATION_ENCRYPTION_KEY") do
  config :subscore, :integration_encryption_key, encryption_key
end

# Google OAuth (for Workspace integrations)
if google_client_id = System.get_env("GOOGLE_CLIENT_ID") do
  config :subscore, :google_oauth,
    client_id: google_client_id,
    client_secret: System.get_env("GOOGLE_CLIENT_SECRET"),
    redirect_uri:
      System.get_env(
        "GOOGLE_OAUTH_REDIRECT_URI",
        "http://localhost:4000/auth/integrations/google/callback"
      )
end

# Frontend URL — used for OAuth callback redirects
if frontend_url = System.get_env("FRONTEND_URL") do
  config :subscore, :frontend_url, frontend_url
end

# QuickBooks OAuth (for financial integrations)
if qb_client_id = System.get_env("QUICKBOOKS_CLIENT_ID") do
  config :subscore, :quickbooks_oauth,
    client_id: qb_client_id,
    client_secret: System.get_env("QUICKBOOKS_CLIENT_SECRET")
end

# Supabase Auth (skip in test — test.exs sets a deterministic secret)
if config_env() != :test do
  supabase_url = System.get_env("SUPABASE_URL", "not-set")

  # Supabase uses ES256 (ECDSA P-256) for JWT signing.
  # The JWK public key is fetched from {SUPABASE_URL}/auth/v1/.well-known/jwks.json
  # and can be set via SUPABASE_JWK env var (JSON string) or will be fetched at startup.
  jwk =
    case System.get_env("SUPABASE_JWK") do
      nil -> nil
      json -> Jason.decode!(json)
    end

  config :subscore, :supabase,
    jwt_secret: System.get_env("SUPABASE_JWT_SECRET", "not-set"),
    url: supabase_url,
    anon_key: System.get_env("SUPABASE_ANON_KEY", "not-set"),
    jwk: jwk
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  config :subscore, Subscore.Repo,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    ssl: true,
    ssl_opts: [verify: :verify_none]

  # Guardian JWT secret — must be set in production
  if jwt_secret = System.get_env("JWT_SECRET") do
    config :subscore, Subscore.Auth.Guardian, secret_key: jwt_secret
  end

  # CORS — production frontend URL
  frontend_url = System.get_env("FRONTEND_URL")

  if frontend_url do
    config :subscore, :cors_origins, [frontend_url, "http://localhost:3000"]
  end

  # Google OAuth — optional; required for Workspace integration features
  if System.get_env("GOOGLE_CLIENT_ID") do
    config :subscore, :google_oauth,
      client_id: System.get_env("GOOGLE_CLIENT_ID"),
      client_secret: System.get_env("GOOGLE_CLIENT_SECRET"),
      redirect_uri:
        System.get_env("GOOGLE_OAUTH_REDIRECT_URI") ||
          "https://subscore-api.fly.dev/auth/integrations/google/callback"
  end

  # Frontend URL — required for OAuth callback redirects
  config :subscore, :frontend_url, frontend_url || "http://localhost:3000"

  # Tigris S3-compatible storage (Fly.io)
  if tigris_bucket = System.get_env("TIGRIS_BUCKET") do
    config :subscore, Subscore.Storage, adapter: Subscore.Storage.S3
    config :subscore, Subscore.Storage.S3, bucket: tigris_bucket

    config :ex_aws,
      access_key_id: System.get_env("AWS_ACCESS_KEY_ID"),
      secret_access_key: System.get_env("AWS_SECRET_ACCESS_KEY"),
      region: System.get_env("AWS_REGION", "auto"),
      s3: [
        scheme: "https://",
        host: "fly.storage.tigris.dev"
      ]
  end

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  encryption_key =
    System.get_env("INTEGRATION_ENCRYPTION_KEY") ||
      raise """
      environment variable INTEGRATION_ENCRYPTION_KEY is missing.
      You can generate one by calling: mix phx.gen.secret 32
      """

  config :subscore, :integration_encryption_key, encryption_key

  host = System.get_env("PHX_HOST") || "example.com"

  config :subscore, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  # Build check_origin list for WebSocket connections
  check_origins = ["https://#{host}"]
  check_origins = if frontend_url, do: [frontend_url | check_origins], else: check_origins

  config :subscore, SubscoreWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    check_origin: check_origins,
    http: [
      # Enable IPv6 and bind on all interfaces.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :subscore, SubscoreWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :subscore, SubscoreWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
