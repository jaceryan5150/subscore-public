#!/bin/sh
# Start script for production container
# Runs migrations + server. Worker is optional (requires Redis).

# Ensure DIRECT_DATABASE_URL is set (Prisma schema requires it for directUrl)
export DIRECT_DATABASE_URL="${DIRECT_DATABASE_URL:-$DATABASE_URL}"

# Apply migrations. Fail loudly if they don't apply — a silent `|| db push`
# fallback would mask a broken migration history (see HARDENING-TODO.md, Cluster B).
echo "Running database migrations..."
npx prisma migrate deploy

# Only start worker if Redis is available (non-empty URL, not localhost in production)
if [ -n "$REDIS_URL" ] && echo "$REDIS_URL" | grep -qv "localhost"; then
  echo "Starting worker in background..."
  node dist/services/queue/analysisWorker.js &
else
  echo "Skipping worker — Redis not configured"
fi

echo "Starting server..."
node dist/server.js
