/**
 * Redis Connection for BullMQ
 * Provides Redis connection configuration for job queues
 *
 * Supports both redis:// (plain) and rediss:// (TLS) URLs.
 * Railway Redis uses TLS by default (rediss://).
 */

import { ConnectionOptions } from "bullmq";

const redisUrl = process.env.REDIS_URL || "redis://localhost:6379";

// Parse Redis URL
const url = new URL(redisUrl);
const isTLS = url.protocol === "rediss:";

export const redisConnection: ConnectionOptions = {
  host: url.hostname || "localhost",
  port: parseInt(url.port) || 6379,
  // Add password if provided in URL
  ...(url.password && { password: url.password }),
  // Enable TLS for rediss:// connections (Railway, managed Redis)
  ...(isTLS && { tls: {} }),
  // Retry strategy
  maxRetriesPerRequest: 3,
  enableReadyCheck: true,
  retryStrategy: (times: number) => {
    const delay = Math.min(times * 50, 2000);
    return delay;
  },
};

export default redisConnection;
