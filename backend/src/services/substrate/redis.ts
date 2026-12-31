/**
 * Substrate Redis Connections
 *
 * Separate from BullMQ connections. Redis pub/sub clients enter subscriber
 * mode and cannot issue regular commands — they MUST be dedicated connections.
 *
 * Minimum 3 Redis connections per process:
 *   1. BullMQ worker (existing in queue/connection.ts)
 *   2. Substrate publisher (commands + PUBLISH)
 *   3. Substrate subscriber (SUBSCRIBE mode — read-only)
 */

import Redis, { type RedisOptions } from 'ioredis';

let publisher: Redis | null = null;
let subscriber: Redis | null = null;

/**
 * Parse Redis URL into ioredis options.
 * Handles rediss:// (TLS) URLs used by Railway/Render.
 */
function parseRedisUrl(url: string): RedisOptions {
  const parsed = new URL(url);
  const isTLS = parsed.protocol === 'rediss:';

  return {
    host: parsed.hostname || 'localhost',
    port: parseInt(parsed.port) || 6379,
    ...(parsed.password && { password: parsed.password }),
    ...(isTLS && { tls: {} }),
    // ioredis auto-restores subscriptions after reconnect (advantage over node-redis)
    lazyConnect: true,
    retryStrategy: (times: number) => Math.min(times * 100, 3000),
  };
}

export function getSubstratePublisher(): Redis {
  if (!publisher) {
    publisher = new Redis(parseRedisUrl(process.env.REDIS_URL || 'redis://localhost:6379'));
  }
  return publisher;
}

export function getSubstrateSubscriber(): Redis {
  if (!subscriber) {
    subscriber = new Redis(parseRedisUrl(process.env.REDIS_URL || 'redis://localhost:6379'));
  }
  return subscriber;
}

export async function shutdownSubstrateRedis(): Promise<void> {
  await Promise.all([
    publisher?.quit().catch(() => {}),
    subscriber?.quit().catch(() => {}),
  ]);
  publisher = null;
  subscriber = null;
}
