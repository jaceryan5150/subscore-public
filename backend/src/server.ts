import app from "./app";
import { validateEnv, printEnvSummary } from "./lib/envValidator";
import prisma from "./db/client";
import { bootstrapSubstrate } from "./services/substrate";
import type { Server } from "http";

// Validate environment variables before starting server
let envConfig: ReturnType<typeof validateEnv> | undefined;
try {
  envConfig = validateEnv();
  printEnvSummary(envConfig);
} catch (error) {
  console.error(error instanceof Error ? error.message : 'Environment validation failed');
  process.exit(1);
}

if (!envConfig) {
  console.error('Environment configuration is undefined');
  process.exit(1);
}

const PORT = envConfig.PORT || 4000;
const SHUTDOWN_TIMEOUT_MS = 30000; // 30 seconds

let server: Server;
let substrateShutdown: (() => Promise<void>) | null = null;

/**
 * Graceful Shutdown Handler
 * Handles SIGTERM signal for clean server shutdown:
 * 1. Stops accepting new connections
 * 2. Waits for existing requests to complete
 * 3. Disconnects database
 * 4. Exits with appropriate code
 */
async function gracefulShutdown(signal: string): Promise<void> {
  console.log(`\n[${signal}] Received shutdown signal, starting graceful shutdown...`);

  // Set a timeout to force shutdown if graceful shutdown takes too long
  const forceShutdownTimeout = setTimeout(() => {
    console.error('[SHUTDOWN] Graceful shutdown timed out, forcing exit');
    process.exit(1);
  }, SHUTDOWN_TIMEOUT_MS);

  try {
    // Stop accepting new connections
    if (server) {
      await new Promise<void>((resolve, reject) => {
        server.close((err: Error | undefined) => {
          if (err) {
            console.error('[SHUTDOWN] Error closing HTTP server:', err);
            reject(err);
          } else {
            console.log('[SHUTDOWN] HTTP server closed');
            resolve();
          }
        });
      });
    }

    // Shut down substrate (PG listener + Redis pub/sub)
    if (substrateShutdown) {
      await substrateShutdown();
      console.log('[SHUTDOWN] Substrate shut down');
    }

    // Disconnect from database
    await prisma.$disconnect();
    console.log('[SHUTDOWN] Database connection closed');

    // Clear the timeout and exit successfully
    clearTimeout(forceShutdownTimeout);
    console.log('[SHUTDOWN] Graceful shutdown completed');
    process.exit(0);
  } catch (error) {
    console.error('[SHUTDOWN] Error during graceful shutdown:', error);
    clearTimeout(forceShutdownTimeout);
    process.exit(1);
  }
}

// Register signal handlers
process.on('SIGTERM', () => gracefulShutdown('SIGTERM'));
process.on('SIGINT', () => gracefulShutdown('SIGINT'));

// Handle uncaught exceptions
process.on('uncaughtException', (error: Error) => {
  console.error('[FATAL] Uncaught exception:', error);
  gracefulShutdown('UNCAUGHT_EXCEPTION');
});

// Handle unhandled promise rejections
process.on('unhandledRejection', (reason: unknown, promise: Promise<unknown>) => {
  console.error('[FATAL] Unhandled rejection at:', promise, 'reason:', reason);
  gracefulShutdown('UNHANDLED_REJECTION');
});

// Start the server
server = app.listen(PORT, async () => {
  console.log(`SUBSCORE backend server running on port ${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/api/health`);
  console.log(`Auth endpoints: http://localhost:${PORT}/api/auth/*`);
  console.log(`Graceful shutdown enabled (timeout: ${SHUTDOWN_TIMEOUT_MS / 1000}s)`);

  // Bootstrap substrate after server starts (non-blocking)
  try {
    const substrate = await bootstrapSubstrate(prisma);
    substrateShutdown = substrate.shutdown;
    // Make substrate service available to routes via app.locals
    app.locals.substrate = substrate.service;
    console.log(`Substrate event mesh initialized`);
  } catch (err) {
    console.error('[SUBSTRATE] Bootstrap failed — running without substrate:', err);
    // Server continues running; substrate features will be unavailable
  }
});
