/**
 * Substrate Bootstrap — Lifecycle Initialization
 *
 * Wires together all substrate components:
 *   Router → Service → Handlers → PG Listener → Redis connections
 *
 * Called once from server.ts after Prisma connects.
 */

import type { PrismaClient } from '@prisma/client';
import { logger } from '../../lib/logger';
import { SubstrateRouter } from './SubstrateRouter';
import { SubstrateService } from './SubstrateService';
import { getSubstratePublisher, shutdownSubstrateRedis } from './redis';
import { registerHandlers } from './handlers';
import { startPgListener } from './pgListener';

export async function bootstrapSubstrate(prisma: PrismaClient): Promise<{
  service: SubstrateService;
  shutdown: () => Promise<void>;
}> {
  const router = new SubstrateRouter();
  const publisher = getSubstratePublisher();

  const service = new SubstrateService({ router, publisher, prisma, logger });

  // Register all automation handlers
  registerHandlers(service);

  logger.info(`Substrate handlers registered: ${router.handlerCount}`);

  // Start PG LISTEN/NOTIFY listener
  // MUST use direct (non-pooled) connection — Neon's pooler drops LISTEN/NOTIFY
  const directUrl = process.env.DIRECT_DATABASE_URL || process.env.DATABASE_URL;
  let pgClient: { end: () => Promise<void> } | null = null;

  if (directUrl) {
    if (!process.env.DIRECT_DATABASE_URL && process.env.NODE_ENV === 'production') {
      logger.warn(
        'DIRECT_DATABASE_URL not set — falling back to DATABASE_URL. ' +
        'LISTEN/NOTIFY may not work through a connection pooler (Neon, Supabase).'
      );
    }
    try {
      pgClient = await startPgListener(directUrl, service);
    } catch (err) {
      logger.error('Failed to start PG listener — substrate will only process app events', {
        error: err instanceof Error ? err.message : String(err),
      });
    }
  } else {
    logger.warn('No database URL set — PG listener disabled');
  }

  const shutdown = async () => {
    if (pgClient) await pgClient.end().catch(() => {});
    await shutdownSubstrateRedis();
    logger.info('Substrate shut down');
  };

  logger.info('Substrate initialized');
  return { service, shutdown };
}
