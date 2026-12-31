/**
 * LLM Response Caching Service
 * Caches OpenAI API responses to reduce costs and improve performance
 *
 * Strategy:
 * - Key: hash(clauseText + systemPrompt + temperature)
 * - TTL: 7 days (604800 seconds)
 * - Tracks cache hit/miss metrics
 */

import Redis from "ioredis";
import { createHash } from "crypto";

const REDIS_URL = process.env.REDIS_URL || "redis://localhost:6379";
const LLM_CACHE_TTL = 7 * 24 * 60 * 60; // 7 days in seconds
const CACHE_KEY_PREFIX = "llm:cache:";

// Metrics tracking
export interface CacheMetrics {
  hits: number;
  misses: number;
  hitRate: number;
}

export class LLMCacheService {
  private redis: Redis;
  private metrics: { hits: number; misses: number } = { hits: 0, misses: 0 };

  constructor() {
    const isTLS = REDIS_URL.startsWith("rediss://");

    this.redis = new Redis(REDIS_URL, {
      maxRetriesPerRequest: 3,
      enableReadyCheck: true,
      // Enable TLS for rediss:// connections (Railway, managed Redis)
      ...(isTLS && { tls: {} }),
      retryStrategy: (times: number) => {
        const delay = Math.min(times * 50, 2000);
        return delay;
      },
    });

    this.redis.on("error", (err) => {
      console.error("[LLM Cache] Redis connection error:", err);
    });

    this.redis.on("connect", () => {
      console.log("[LLM Cache] Redis connected successfully");
    });
  }

  /**
   * Generate a cache key from LLM request parameters
   */
  private generateCacheKey(
    input: string,
    systemPrompt: string,
    temperature: number = 0.1,
    model: string = "gpt-4o-mini",
  ): string {
    const content = `${input}|${systemPrompt}|${temperature}|${model}`;
    const hash = createHash("sha256").update(content).digest("hex");
    return `${CACHE_KEY_PREFIX}${hash}`;
  }

  /**
   * Get cached LLM response
   */
  async get(
    input: string,
    systemPrompt: string,
    temperature?: number,
    model?: string,
  ): Promise<string | null> {
    try {
      const key = this.generateCacheKey(
        input,
        systemPrompt,
        temperature,
        model,
      );
      const cached = await this.redis.get(key);

      if (cached) {
        this.metrics.hits++;
        console.log(
          `[LLM Cache] HIT - ${input.substring(0, 50)}... (hit rate: ${this.getHitRate().toFixed(2)}%)`,
        );
        return cached;
      }

      this.metrics.misses++;
      console.log(
        `[LLM Cache] MISS - ${input.substring(0, 50)}... (hit rate: ${this.getHitRate().toFixed(2)}%)`,
      );
      return null;
    } catch (error) {
      console.error("[LLM Cache] Error getting from cache:", error);
      return null; // Fail gracefully - return null and proceed with LLM call
    }
  }

  /**
   * Store LLM response in cache
   */
  async set(
    input: string,
    systemPrompt: string,
    response: string,
    temperature?: number,
    model?: string,
  ): Promise<void> {
    try {
      const key = this.generateCacheKey(
        input,
        systemPrompt,
        temperature,
        model,
      );
      await this.redis.setex(key, LLM_CACHE_TTL, response);
      console.log(
        `[LLM Cache] STORED - ${input.substring(0, 50)}... (TTL: 7 days)`,
      );
    } catch (error) {
      console.error("[LLM Cache] Error setting cache:", error);
      // Fail gracefully - don't throw, just log
    }
  }

  /**
   * Get current cache hit rate
   */
  getHitRate(): number {
    const total = this.metrics.hits + this.metrics.misses;
    if (total === 0) return 0;
    return (this.metrics.hits / total) * 100;
  }

  /**
   * Get cache metrics
   */
  getMetrics(): CacheMetrics {
    return {
      hits: this.metrics.hits,
      misses: this.metrics.misses,
      hitRate: this.getHitRate(),
    };
  }

  /**
   * Reset metrics
   */
  resetMetrics(): void {
    this.metrics = { hits: 0, misses: 0 };
  }

  /**
   * Clear all LLM cache entries
   */
  async clearCache(): Promise<number> {
    try {
      const keys = await this.redis.keys(`${CACHE_KEY_PREFIX}*`);
      if (keys.length === 0) {
        return 0;
      }
      const deleted = await this.redis.del(...keys);
      console.log(`[LLM Cache] Cleared ${deleted} cache entries`);
      return deleted;
    } catch (error) {
      console.error("[LLM Cache] Error clearing cache:", error);
      return 0;
    }
  }

  /**
   * Get cache size (number of cached entries)
   */
  async getCacheSize(): Promise<number> {
    try {
      const keys = await this.redis.keys(`${CACHE_KEY_PREFIX}*`);
      return keys.length;
    } catch (error) {
      console.error("[LLM Cache] Error getting cache size:", error);
      return 0;
    }
  }

  /**
   * Close Redis connection
   */
  async close(): Promise<void> {
    await this.redis.quit();
  }
}

// Singleton instance
let cacheInstance: LLMCacheService | null = null;

/**
 * Get singleton LLM cache instance
 */
export function getLLMCacheService(): LLMCacheService {
  if (!cacheInstance) {
    cacheInstance = new LLMCacheService();
  }
  return cacheInstance;
}

export default getLLMCacheService;
