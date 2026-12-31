/**
 * AI Cache
 * Caching layer for AI responses to reduce costs and latency
 */

import crypto from "crypto";
import type { AIModel, CacheEntry } from "./types";

// In-memory cache for development
// TODO: Move to Redis for production
const cache = new Map<string, CacheEntry<any>>();

// Default TTL: 1 hour
const DEFAULT_TTL_SECONDS = 3600;

export class AICache {
    private cache: Map<string, CacheEntry<any>> = cache;
    private hitCount = 0;
    private missCount = 0;

    /**
     * Generate a cache key from request parameters
     */
    generateKey(params: {
        systemPrompt: string;
        userPrompt: string;
        model?: AIModel;
        responseFormat?: string;
    }): string {
        const content = JSON.stringify({
            system: params.systemPrompt,
            user: params.userPrompt,
            model: params.model,
            format: params.responseFormat,
        });

        return crypto.createHash("sha256").update(content).digest("hex");
    }

    /**
     * Get a cached response if available and not expired
     */
    get<T>(key: string): CacheEntry<T> | null {
        const entry = this.cache.get(key);

        if (!entry) {
            this.missCount++;
            return null;
        }

        // Check expiration
        if (new Date() > entry.expiresAt) {
            this.cache.delete(key);
            this.missCount++;
            return null;
        }

        // Update hit count
        entry.hitCount++;
        this.hitCount++;

        console.log(`[AICache] HIT | key:${key.substring(0, 8)}... | hits:${entry.hitCount}`);

        return entry as CacheEntry<T>;
    }

    /**
     * Store a response in cache
     */
    set<T>(
        key: string,
        data: T,
        model: AIModel,
        ttlSeconds: number = DEFAULT_TTL_SECONDS
    ): void {
        const now = new Date();
        const entry: CacheEntry<T> = {
            data,
            model,
            createdAt: now,
            expiresAt: new Date(now.getTime() + ttlSeconds * 1000),
            hitCount: 0,
        };

        this.cache.set(key, entry);

        console.log(
            `[AICache] SET | key:${key.substring(0, 8)}... | ttl:${ttlSeconds}s | model:${model}`
        );
    }

    /**
     * Delete a specific cache entry
     */
    delete(key: string): boolean {
        return this.cache.delete(key);
    }

    /**
     * Clear cache entries matching a pattern (or all if no pattern)
     */
    clear(pattern?: string): number {
        if (!pattern) {
            const count = this.cache.size;
            this.cache.clear();
            console.log(`[AICache] Cleared all ${count} entries`);
            return count;
        }

        let count = 0;
        for (const key of this.cache.keys()) {
            if (key.includes(pattern)) {
                this.cache.delete(key);
                count++;
            }
        }

        console.log(`[AICache] Cleared ${count} entries matching pattern: ${pattern}`);
        return count;
    }

    /**
     * Get cache statistics
     */
    getStats(): {
        size: number;
        hitCount: number;
        missCount: number;
        hitRate: number;
    } {
        const total = this.hitCount + this.missCount;
        return {
            size: this.cache.size,
            hitCount: this.hitCount,
            missCount: this.missCount,
            hitRate: total > 0 ? this.hitCount / total : 0,
        };
    }

    /**
     * Clean up expired entries
     */
    cleanup(): number {
        const now = new Date();
        let count = 0;

        for (const [key, entry] of this.cache.entries()) {
            if (now > entry.expiresAt) {
                this.cache.delete(key);
                count++;
            }
        }

        if (count > 0) {
            console.log(`[AICache] Cleaned up ${count} expired entries`);
        }

        return count;
    }
}

// Export singleton instance
export const aiCache = new AICache();

// Start periodic cleanup every 5 minutes
setInterval(() => {
    aiCache.cleanup();
}, 5 * 60 * 1000);
