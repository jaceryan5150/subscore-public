/**
 * LLM Cache Service Tests
 * Tests Redis caching functionality for LLM responses
 */

import { getLLMCacheService } from "../../src/services/cache/llmCacheService";

describe("LLM Cache Service", () => {
  const cache = getLLMCacheService();
  const testInput = "What is the capital of France?";
  const testSystemPrompt = "You are a helpful assistant.";
  const testResponse = "The capital of France is Paris.";
  const testModel = "gpt-4o-mini";

  beforeAll(async () => {
    // Clear cache before tests
    await cache.flush();
  });

  afterAll(async () => {
    // Clean up
    await cache.flush();
    await cache.disconnect();
  });

  describe("Cache Operations", () => {
    it("should return null for cache miss", async () => {
      const result = await cache.get(
        "nonexistent input",
        testSystemPrompt,
        0.1,
        testModel,
      );
      expect(result).toBeNull();
    });

    it("should successfully cache and retrieve LLM response", async () => {
      // Set cache
      await cache.set(
        testInput,
        testSystemPrompt,
        testResponse,
        0.1,
        testModel,
      );

      // Get from cache
      const cached = await cache.get(
        testInput,
        testSystemPrompt,
        0.1,
        testModel,
      );
      expect(cached).toBe(testResponse);
    });

    it("should generate different cache keys for different inputs", async () => {
      const input1 = "Question 1";
      const input2 = "Question 2";
      const response1 = "Answer 1";
      const response2 = "Answer 2";

      await cache.set(input1, testSystemPrompt, response1, 0.1, testModel);
      await cache.set(input2, testSystemPrompt, response2, 0.1, testModel);

      const cached1 = await cache.get(input1, testSystemPrompt, 0.1, testModel);
      const cached2 = await cache.get(input2, testSystemPrompt, 0.1, testModel);

      expect(cached1).toBe(response1);
      expect(cached2).toBe(response2);
    });

    it("should generate different cache keys for different system prompts", async () => {
      const systemPrompt1 = "Prompt 1";
      const systemPrompt2 = "Prompt 2";
      const response1 = "Answer 1";
      const response2 = "Answer 2";

      await cache.set(testInput, systemPrompt1, response1, 0.1, testModel);
      await cache.set(testInput, systemPrompt2, response2, 0.1, testModel);

      const cached1 = await cache.get(testInput, systemPrompt1, 0.1, testModel);
      const cached2 = await cache.get(testInput, systemPrompt2, 0.1, testModel);

      expect(cached1).toBe(response1);
      expect(cached2).toBe(response2);
    });

    it("should generate different cache keys for different temperatures", async () => {
      const response1 = "Answer with temp 0.1";
      const response2 = "Answer with temp 0.7";

      await cache.set(testInput, testSystemPrompt, response1, 0.1, testModel);
      await cache.set(testInput, testSystemPrompt, response2, 0.7, testModel);

      const cached1 = await cache.get(
        testInput,
        testSystemPrompt,
        0.1,
        testModel,
      );
      const cached2 = await cache.get(
        testInput,
        testSystemPrompt,
        0.7,
        testModel,
      );

      expect(cached1).toBe(response1);
      expect(cached2).toBe(response2);
    });

    it("should generate different cache keys for different models", async () => {
      const response1 = "Answer from gpt-4o-mini";
      const response2 = "Answer from gpt-4o";

      await cache.set(
        testInput,
        testSystemPrompt,
        response1,
        0.1,
        "gpt-4o-mini",
      );
      await cache.set(testInput, testSystemPrompt, response2, 0.1, "gpt-4o");

      const cached1 = await cache.get(
        testInput,
        testSystemPrompt,
        0.1,
        "gpt-4o-mini",
      );
      const cached2 = await cache.get(
        testInput,
        testSystemPrompt,
        0.1,
        "gpt-4o",
      );

      expect(cached1).toBe(response1);
      expect(cached2).toBe(response2);
    });
  });

  describe("Cache Metrics", () => {
    beforeEach(async () => {
      await cache.flush();
      cache.resetMetrics();
    });

    it("should track cache hits and misses", async () => {
      // Cache miss
      await cache.get("miss1", testSystemPrompt, 0.1, testModel);

      // Cache set
      await cache.set("hit1", testSystemPrompt, "response", 0.1, testModel);

      // Cache hit
      await cache.get("hit1", testSystemPrompt, 0.1, testModel);

      // Another miss
      await cache.get("miss2", testSystemPrompt, 0.1, testModel);

      const metrics = cache.getMetrics();
      expect(metrics.hits).toBe(1);
      expect(metrics.misses).toBe(2);
      expect(metrics.hitRate).toBeCloseTo(0.33, 2);
    });

    it("should calculate correct hit rate", async () => {
      // Set 3 cached responses
      await cache.set("q1", testSystemPrompt, "a1", 0.1, testModel);
      await cache.set("q2", testSystemPrompt, "a2", 0.1, testModel);
      await cache.set("q3", testSystemPrompt, "a3", 0.1, testModel);

      // 3 hits
      await cache.get("q1", testSystemPrompt, 0.1, testModel);
      await cache.get("q2", testSystemPrompt, 0.1, testModel);
      await cache.get("q3", testSystemPrompt, 0.1, testModel);

      // 1 miss
      await cache.get("q4", testSystemPrompt, 0.1, testModel);

      const metrics = cache.getMetrics();
      expect(metrics.hits).toBe(3);
      expect(metrics.misses).toBe(1);
      expect(metrics.hitRate).toBe(0.75); // 3/4 = 75%
    });

    it("should reset metrics correctly", async () => {
      await cache.set("q1", testSystemPrompt, "a1", 0.1, testModel);
      await cache.get("q1", testSystemPrompt, 0.1, testModel);

      cache.resetMetrics();

      const metrics = cache.getMetrics();
      expect(metrics.hits).toBe(0);
      expect(metrics.misses).toBe(0);
      expect(metrics.hitRate).toBe(0);
    });
  });

  describe("Cache Flushing", () => {
    it("should clear all cached entries", async () => {
      // Set multiple cache entries
      await cache.set("q1", testSystemPrompt, "a1", 0.1, testModel);
      await cache.set("q2", testSystemPrompt, "a2", 0.1, testModel);

      // Verify they're cached
      expect(await cache.get("q1", testSystemPrompt, 0.1, testModel)).toBe(
        "a1",
      );
      expect(await cache.get("q2", testSystemPrompt, 0.1, testModel)).toBe(
        "a2",
      );

      // Flush cache
      await cache.flush();

      // Verify cache is empty
      expect(
        await cache.get("q1", testSystemPrompt, 0.1, testModel),
      ).toBeNull();
      expect(
        await cache.get("q2", testSystemPrompt, 0.1, testModel),
      ).toBeNull();
    });
  });
});
