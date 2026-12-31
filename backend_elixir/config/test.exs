import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
# Test database — uses unpooled Neon connection for Ecto Sandbox compatibility
# PgBouncer (pooled) doesn't support the transaction wrapping Sandbox needs
config :subscore, Subscore.Repo,
  url: System.get_env("DATABASE_URL_UNPOOLED") || System.get_env("DATABASE_URL"),
  ssl: [verify: :verify_none],
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: 10,
  # Increase queue patience for integration tests where the orchestrator
  # and the poll loop both need concurrent DB access.
  queue_target: 5000,
  queue_interval: 1000

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :subscore, SubscoreWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "pD6V0SG5FrL8XLgZTHX6eWG+ZKfWC3skEt1GKNY9ZH24p29ztz7hv29MMofcI4gG",
  server: false

# Use mock LLM provider in tests
config :subscore, :llm_provider, Subscore.Kernel.LLM.Providers.Mock

# Use mock EmbeddingClient in tests
config :subscore, :embedding_client, Subscore.Kernel.EmbeddingClient.Mock

# Enable Req.Test plug adapter for HTTP mocking
config :subscore, :req_test_mode, true

# Disable periodic insight generation during tests (sandbox incompatible)
config :subscore, :insight_engine_schedule, false

# Integration encryption key for OAuth token tests
config :subscore, :integration_encryption_key, "n0om0+IOqJKwOufkW3B9mwuEPkjgxk6VVkW8"

# Supabase JWT secret for test token generation
config :subscore, :supabase,
  jwt_secret: "ctzvKKCaEu1ZaaXTRhEx8FwpVf9H1hezTIhoz9uQ7I",
  url: "https://test.supabase.co",
  anon_key: "test"

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
