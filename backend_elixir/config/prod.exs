import Config

# SSL is terminated at the Fly.io proxy (force_https = true in fly.toml).
# No force_ssl needed here — the app only receives HTTP internally.

# Do not print debug messages in production
config :logger, level: :info

# Runtime production configuration, including reading
# of environment variables, is done on config/runtime.exs.
