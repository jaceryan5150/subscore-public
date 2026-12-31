# ─────────────────────────────────────────────────────────────────────
# SubScore — Elixir/Phoenix Dockerfile
# Multi-stage build: Elixir release binary on a slim Debian runtime.
#
# Build:
#   docker build -t subscore-backend ./backend_elixir
#
# Run locally:
#   docker run -p 4000:4000 --env-file .env subscore-backend
#
# Fly.io:
#   - Tigris storage: set TIGRIS_BUCKET env var (auto-injected by fly storage)
#   - Local dev: files stored at priv/uploads/ via Storage.Local
# ─────────────────────────────────────────────────────────────────────

# ── Stage 1: Builder ──────────────────────────────────────────────────
FROM hexpm/elixir:1.18.2-erlang-27.2-debian-bookworm-20250113-slim AS builder

# Build dependencies: git (for mix deps), build-essential (for bcrypt_elixir NIF)
RUN apt-get update -y && \
    apt-get install -y build-essential git && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

WORKDIR /app

ENV MIX_ENV=prod

# Install hex and rebar
RUN mix local.hex --force && mix local.rebar --force

# Fetch deps before copying source — maximises layer cache reuse on re-builds
# Paths are relative to repo root (Fly build context = fly.toml directory)
COPY backend_elixir/mix.exs backend_elixir/mix.lock ./
RUN mix deps.get --only prod
RUN mix deps.compile

# Copy application source
COPY backend_elixir/config config/
COPY backend_elixir/lib lib/
COPY backend_elixir/priv priv/

# Compile and assemble the OTP release
RUN mix compile
RUN mix release

# ── Stage 2: Runtime ──────────────────────────────────────────────────
FROM debian:bookworm-slim AS app

# Runtime deps:
#   libstdc++6, libssl3  — required by Erlang/OTP and bcrypt NIF
#   openssl, ca-certificates — TLS for outbound API calls (Neon, Anthropic)
#   libncurses5 — required by the Erlang runtime
#   curl — used by the HEALTHCHECK below
#   poppler-utils — pdftotext + pdfinfo for PDF text extraction
RUN apt-get update -y && \
    apt-get install -y \
      libstdc++6 \
      libssl3 \
      openssl \
      ca-certificates \
      libncurses5 \
      locales \
      curl \
      poppler-utils && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

# Set locale (Elixir string operations expect UTF-8)
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR /app

# Copy the compiled release from the builder stage
COPY --from=builder /app/_build/prod/rel/subscore ./

# ── Runtime environment ───────────────────────────────────────────────
# PHX_SERVER=true tells the Phoenix release to start the HTTP endpoint.
# PORT is set here as a fallback; Cloud Run will override it automatically.
ENV PHX_SERVER=true
ENV PORT=4000

# ── File uploads ──────────────────────────────────────────────────────
# In prod: TIGRIS_BUCKET env var activates S3 adapter (Tigris on Fly.io).
# In dev/local Docker: Storage.Local writes to priv/uploads/ (ephemeral).
# Pre-create the directory for local/fallback use.
RUN mkdir -p /app/lib/subscore-0.1.0/priv/uploads

EXPOSE 4000

# HEALTHCHECK used by `docker run` locally.
# Cloud Run uses its own HTTP health check pointed at GET /api/health.
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD curl --silent --fail http://localhost:${PORT}/api/health || exit 1

CMD ["bin/subscore", "start"]
