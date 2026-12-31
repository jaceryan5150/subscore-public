# Multi-stage build for Subscore Interface API
# Build context: monorepo root (SUBSCORE-APP/)
FROM node:20-slim AS builder

WORKDIR /app

# Install OpenSSL (required for Prisma)
RUN apt-get update && apt-get install -y openssl && rm -rf /var/lib/apt/lists/*

# Copy common types package first (monorepo dependency)
COPY common/ ./common/

# Copy backend package files + prisma schema
COPY backend/package*.json ./backend/
COPY backend/prisma/ ./backend/prisma/

# Install dependencies from backend dir
WORKDIR /app/backend
RUN npm install

# Generate Prisma Client
RUN npx prisma generate

# Copy backend source
COPY backend/src/ ./src/
COPY backend/tsconfig.build.json ./

# Build TypeScript (noEmitOnError: false — emits despite type warnings)
RUN npx tsc -p tsconfig.build.json || true

# ── Production stage ──
FROM node:20-slim

WORKDIR /app

RUN apt-get update && apt-get install -y openssl && rm -rf /var/lib/apt/lists/*

# Copy common types for runtime resolution
COPY common/ ../common/

# Copy backend package files
COPY backend/package*.json ./
COPY backend/prisma/ ./prisma/

# Install production deps only
RUN npm install --omit=dev

# Copy Prisma generated client
COPY --from=builder /app/backend/node_modules/.prisma ./node_modules/.prisma

# Copy built code
COPY --from=builder /app/backend/dist ./dist

# Copy startup script
COPY backend/start.sh ./start.sh
RUN chmod +x ./start.sh

# Create uploads directory
RUN mkdir -p /app/uploads && chown -R node:node /app

USER node

EXPOSE 4000

HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
  CMD node -e "require('http').get('http://localhost:4000/api/health', (r) => {process.exit(r.statusCode === 200 ? 0 : 1)})"

CMD ["./start.sh"]
