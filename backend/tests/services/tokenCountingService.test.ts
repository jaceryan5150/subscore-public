/**
 * Token Counting Service Tests
 * Tests tiktoken-based token counting and cost calculation
 */

import { getTokenCountingService } from "../../src/services/monitoring/tokenCountingService";

describe("Token Counting Service", () => {
  let service: ReturnType<typeof getTokenCountingService>;

  beforeEach(() => {
    service = getTokenCountingService();
    service.resetMetrics();
  });

  describe("Token Counting", () => {
    it("should count tokens in simple text", () => {
      const text = "Hello, world!";
      const count = service.countTokens(text, "gpt-4o-mini");

      expect(count).toBeGreaterThan(0);
      expect(count).toBeLessThan(10); // Simple text should be few tokens
    });

    it("should count more tokens for longer text", () => {
      const shortText = "Hello";
      const longText =
        "Hello world, this is a much longer piece of text that should result in more tokens being counted.";

      const shortCount = service.countTokens(shortText, "gpt-4o-mini");
      const longCount = service.countTokens(longText, "gpt-4o-mini");

      expect(longCount).toBeGreaterThan(shortCount);
    });

    it("should handle empty text", () => {
      const count = service.countTokens("", "gpt-4o-mini");
      expect(count).toBe(0);
    });

    it("should count tokens for different models", () => {
      const text = "This is a test sentence.";

      const miniCount = service.countTokens(text, "gpt-4o-mini");
      const gpt4Count = service.countTokens(text, "gpt-4o");

      // Token counts may vary slightly between models
      expect(miniCount).toBeGreaterThan(0);
      expect(gpt4Count).toBeGreaterThan(0);
    });

    it("should count tokens in messages array", () => {
      const messages = [
        { role: "system", content: "You are a helpful assistant." },
        { role: "user", content: "What is the capital of France?" },
        { role: "assistant", content: "The capital of France is Paris." },
      ];

      const count = service.countMessagesTokens(messages, "gpt-4o-mini");

      expect(count).toBeGreaterThan(0);
      // Should include overhead for role tokens and message formatting
      const combinedTextLength = messages.reduce(
        (sum, m) => sum + m.content.length,
        0,
      );
      const approximateTokens = combinedTextLength / 4; // Rough estimate
      expect(count).toBeGreaterThan(approximateTokens * 0.5); // Allow margin
    });
  });

  describe("Cost Calculation", () => {
    it("should calculate cost for gpt-4o-mini", () => {
      const inputTokens = 1000;
      const outputTokens = 500;

      const usage = service.calculateCost(
        inputTokens,
        outputTokens,
        "gpt-4o-mini",
      );

      expect(usage.inputTokens).toBe(1000);
      expect(usage.outputTokens).toBe(500);
      expect(usage.totalTokens).toBe(1500);
      expect(usage.inputCost).toBeCloseTo(0.00015, 6); // $0.15 per 1M
      expect(usage.outputCost).toBeCloseTo(0.0003, 6); // $0.60 per 1M
      expect(usage.totalCost).toBeCloseTo(0.00045, 6);
    });

    it("should calculate cost for gpt-4o", () => {
      const inputTokens = 1000;
      const outputTokens = 500;

      const usage = service.calculateCost(inputTokens, outputTokens, "gpt-4o");

      expect(usage.inputCost).toBeCloseTo(0.0025, 6); // $2.50 per 1M
      expect(usage.outputCost).toBeCloseTo(0.005, 6); // $10.00 per 1M
      expect(usage.totalCost).toBeCloseTo(0.0075, 6);
    });

    it("should calculate cost for gpt-4-turbo", () => {
      const inputTokens = 1000;
      const outputTokens = 500;

      const usage = service.calculateCost(
        inputTokens,
        outputTokens,
        "gpt-4-turbo",
      );

      expect(usage.inputCost).toBeCloseTo(0.01, 6); // $10.00 per 1M
      expect(usage.outputCost).toBeCloseTo(0.015, 6); // $30.00 per 1M
      expect(usage.totalCost).toBeCloseTo(0.025, 6);
    });

    it("should handle zero tokens", () => {
      const usage = service.calculateCost(0, 0, "gpt-4o-mini");

      expect(usage.totalCost).toBe(0);
    });
  });

  describe("Usage Tracking", () => {
    it("should track API call usage", () => {
      service.trackUsage(1000, 500, "gpt-4o-mini");

      const metrics = service.getMetrics();

      expect(metrics.totalCalls).toBe(1);
      expect(metrics.totalInputTokens).toBe(1000);
      expect(metrics.totalOutputTokens).toBe(500);
      expect(metrics.totalCost).toBeCloseTo(0.00045, 6);
    });

    it("should accumulate multiple API calls", () => {
      service.trackUsage(1000, 500, "gpt-4o-mini");
      service.trackUsage(2000, 1000, "gpt-4o-mini");
      service.trackUsage(500, 250, "gpt-4o-mini");

      const metrics = service.getMetrics();

      expect(metrics.totalCalls).toBe(3);
      expect(metrics.totalInputTokens).toBe(3500);
      expect(metrics.totalOutputTokens).toBe(1750);
    });

    it("should calculate average token usage", () => {
      service.trackUsage(1000, 500, "gpt-4o-mini");
      service.trackUsage(2000, 1000, "gpt-4o-mini");

      const metrics = service.getMetrics();

      expect(metrics.averageInputTokens).toBe(1500); // (1000 + 2000) / 2
      expect(metrics.averageOutputTokens).toBe(750); // (500 + 1000) / 2
    });

    it("should calculate average cost per call", () => {
      service.trackUsage(1000, 500, "gpt-4o-mini");
      service.trackUsage(2000, 1000, "gpt-4o-mini");

      const metrics = service.getMetrics();

      const expectedTotalCost =
        (1000 / 1_000_000) * 0.15 +
        (500 / 1_000_000) * 0.6 +
        (2000 / 1_000_000) * 0.15 +
        (1000 / 1_000_000) * 0.6;

      expect(metrics.totalCost).toBeCloseTo(expectedTotalCost, 6);
      expect(metrics.averageCost).toBeCloseTo(expectedTotalCost / 2, 6);
    });
  });

  describe("Metrics Reset", () => {
    it("should reset all metrics to zero", () => {
      service.trackUsage(1000, 500, "gpt-4o-mini");
      service.trackUsage(2000, 1000, "gpt-4o-mini");

      service.resetMetrics();

      const metrics = service.getMetrics();

      expect(metrics.totalCalls).toBe(0);
      expect(metrics.totalInputTokens).toBe(0);
      expect(metrics.totalOutputTokens).toBe(0);
      expect(metrics.totalCost).toBe(0);
      expect(metrics.averageInputTokens).toBe(0);
      expect(metrics.averageOutputTokens).toBe(0);
      expect(metrics.averageCost).toBe(0);
    });
  });

  describe("Real-world Scenarios", () => {
    it("should accurately estimate cost for typical clause classification", () => {
      const clauseText = `
        INDEMNITY. Subcontractor shall indemnify, defend, and hold harmless Contractor,
        Owner, and their officers, directors, employees, and agents from and against any
        and all claims, damages, losses, and expenses, including but not limited to
        attorneys' fees, arising out of or resulting from the performance of the Work,
        provided that such claim, damage, loss, or expense is attributable to bodily
        injury, sickness, disease, or death, or to injury to or destruction of tangible
        property, but only to the extent caused by the negligent acts or omissions of
        Subcontractor or anyone directly or indirectly employed by Subcontractor.
      `;

      const systemPrompt =
        "You are a legal clause classifier. Classify the following clause.";

      const inputTokens = service.countMessagesTokens(
        [
          { role: "system", content: systemPrompt },
          { role: "user", content: clauseText },
        ],
        "gpt-4o-mini",
      );

      const outputTokens = 50; // Typical response length

      const usage = service.calculateCost(
        inputTokens,
        outputTokens,
        "gpt-4o-mini",
      );

      // Should be very cheap for mini model
      expect(usage.totalCost).toBeLessThan(0.01); // Less than $0.01
      expect(usage.inputTokens).toBeGreaterThan(50); // Non-trivial input
    });

    it("should track costs for batch processing simulation", () => {
      // Simulate processing 100 clauses
      for (let i = 0; i < 100; i++) {
        service.trackUsage(150, 50, "gpt-4o-mini"); // Average tokens per clause
      }

      const metrics = service.getMetrics();

      expect(metrics.totalCalls).toBe(100);
      expect(metrics.totalInputTokens).toBe(15000);
      expect(metrics.totalOutputTokens).toBe(5000);
      expect(metrics.totalCost).toBeLessThan(0.05); // Should be cheap with mini model
    });
  });
});
