# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :subscore,
  ecto_repos: [Subscore.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

# Register pgvector Postgrex extensions so the vector type is handled correctly
config :subscore, Subscore.Repo, types: Subscore.PostgrexTypes

# Configure the endpoint
config :subscore, SubscoreWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: SubscoreWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Subscore.PubSub,
  live_view: [signing_salt: "6dMcFnx1PuOpyZUokPWAMxl"]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Storage adapter — Local for dev/test, S3 (Tigris) for prod
config :subscore, Subscore.Storage, adapter: Subscore.Storage.Local

# Supabase Auth — replaces Guardian for JWT validation
config :subscore, :supabase,
  jwt_secret: "not-set",
  url: "not-set",
  anon_key: "not-set"

# LLM Provider configuration
config :subscore, :llm_provider, Subscore.Kernel.LLM.Providers.Claude
config :subscore, :anthropic_api_key, "not-set"
config :subscore, :openai_api_key, "not-set"
config :subscore, :openrouter_api_key, "not-set"
config :subscore, :model_routing_profile, :safe

# CORS — allowed origins for the Next.js frontend
config :subscore, :cors_origins, ["http://localhost:3000"]

# Guardian JWT auth — dev/test secret (overridden in runtime.exs for prod)
config :subscore, Subscore.Auth.Guardian,
  issuer: "subscore",
  secret_key: "LISUifVqpcH2xKwJsWt8B8i7aQSJzL2vuIDV+mppJ+RB"

# Google OAuth — dev values overridden in runtime.exs
config :subscore, :google_oauth,
  client_id: "not-set",
  client_secret: "not-set",
  redirect_uri: "http://localhost:4000/auth/integrations/google/callback"

# Frontend URL — used for OAuth callback redirects
config :subscore, :frontend_url, "http://localhost:3000"

# Rate limiting — ETS backend with 4-hour window retention
config :hammer,
  backend: {Hammer.Backend.ETS, [expiry_ms: 60_000 * 60 * 4, cleanup_interval_ms: 60_000 * 10]}

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
