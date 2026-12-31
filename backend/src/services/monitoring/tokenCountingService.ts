/**
 * Token Counting Service
 * Uses tiktoken to accurately count tokens for OpenAI API calls
 * Tracks usage and costs for monitoring and optimization
 */

import { encoding_for_model, TiktokenModel } from "tiktoken";

// OpenAI pricing (as of 2024) - per 1M tokens
const PRICING = {
  "gpt-4o-mini": {
    input: 0.15, // $0.15 per 1M input tokens
    output: 0.6, // $0.60 per 1M output tokens
  },
  "gpt-4o": {
    input: 2.5, // $2.50 per 1M input tokens
    output: 10.0, // $10.00 per 1M output tokens
  },
  "gpt-4-turbo": {
    input: 10.0, // $10.00 per 1M input tokens
    output: 30.0, // $30.00 per 1M output tokens
  },
} as const;

export interface TokenUsage {
  inputTokens: number;
  outputTokens: number;
  totalTokens: number;
  inputCost: number; // in USD
  outputCost: number; // in USD
  totalCost: number; // in USD
}

export interface TokenCountingMetrics {
  totalCalls: number;
  totalInputTokens: number;
  totalOutputTokens: number;
  totalCost: number;
  averageInputTokens: number;
  averageOutputTokens: number;
  averageCost: number;
}

export class TokenCountingService {
  private metrics: {
    calls: number;
    inputTokens: number;
    outputTokens: number;
    cost: number;
  } = {
    calls: 0,
    inputTokens: 0,
    outputTokens: 0,
    cost: 0,
  };

  /**
   * Count tokens in text for a specific model
   */
  countTokens(text: string, model: TiktokenModel = "gpt-4o-mini"): number {
    try {
      const encoder = encoding_for_model(model);
      const tokens = encoder.encode(text);
      const count = tokens.length;
      encoder.free(); // Free memory
      return count;
    } catch (error) {
      console.error(`[TokenCounting] Error counting tokens:`, error);
      // Fallback: rough estimate (4 chars per token)
      return Math.ceil(text.length / 4);
    }
  }

  /**
   * Count tokens for a messages array (chat completion format)
   */
  countMessagesTokens(
    messages: Array<{ role: string; content: string }>,
    model: TiktokenModel = "gpt-4o-mini",
  ): number {
    try {
      const encoder = encoding_for_model(model);
      let totalTokens = 0;

      // Each message has overhead: <|start|>role\n{content}<|end|>
      const messageOverhead = 4; // Approximate overhead per message

      for (const message of messages) {
        totalTokens += messageOverhead;
        totalTokens += encoder.encode(message.role).length;
        totalTokens += encoder.encode(message.content).length;
      }

      // Add 3 tokens for the reply priming
      totalTokens += 3;

      encoder.free();
      return totalTokens;
    } catch (error) {
      console.error(`[TokenCounting] Error counting message tokens:`, error);
      // Fallback: sum text lengths
      const totalChars = messages.reduce(
        (sum, msg) => sum + msg.content.length,
        0,
      );
      return Math.ceil(totalChars / 4);
    }
  }

  /**
   * Calculate cost for token usage
   */
  calculateCost(
    inputTokens: number,
    outputTokens: number,
    model: keyof typeof PRICING = "gpt-4o-mini",
  ): TokenUsage {
    const pricing = PRICING[model];
    const inputCost = (inputTokens / 1_000_000) * pricing.input;
    const outputCost = (outputTokens / 1_000_000) * pricing.output;
    const totalCost = inputCost + outputCost;

    return {
      inputTokens,
      outputTokens,
      totalTokens: inputTokens + outputTokens,
      inputCost,
      outputCost,
      totalCost,
    };
  }

  /**
   * Track an API call's token usage
   */
  trackUsage(
    inputTokens: number,
    outputTokens: number,
    model: keyof typeof PRICING = "gpt-4o-mini",
  ): TokenUsage {
    const usage = this.calculateCost(inputTokens, outputTokens, model);

    // Update metrics
    this.metrics.calls++;
    this.metrics.inputTokens += inputTokens;
    this.metrics.outputTokens += outputTokens;
    this.metrics.cost += usage.totalCost;

    console.log(
      `[TokenCounting] Call tracked - Input: ${inputTokens}, Output: ${outputTokens}, Cost: $${usage.totalCost.toFixed(4)}`,
    );

    return usage;
  }

  /**
   * Get current metrics
   */
  getMetrics(): TokenCountingMetrics {
    const { calls, inputTokens, outputTokens, cost } = this.metrics;

    return {
      totalCalls: calls,
      totalInputTokens: inputTokens,
      totalOutputTokens: outputTokens,
      totalCost: cost,
      averageInputTokens: calls > 0 ? inputTokens / calls : 0,
      averageOutputTokens: calls > 0 ? outputTokens / calls : 0,
      averageCost: calls > 0 ? cost / calls : 0,
    };
  }

  /**
   * Reset metrics
   */
  resetMetrics(): void {
    this.metrics = {
      calls: 0,
      inputTokens: 0,
      outputTokens: 0,
      cost: 0,
    };
    console.log(`[TokenCounting] Metrics reset`);
  }

  /**
   * Log current metrics summary
   */
  logMetricsSummary(): void {
    const metrics = this.getMetrics();
    console.log(`
╔════════════════════════════════════════════════════════════════╗
║                    TOKEN USAGE METRICS                         ║
╠════════════════════════════════════════════════════════════════╣
║ Total API Calls:        ${metrics.totalCalls.toString().padStart(10)}                         ║
║ Total Input Tokens:     ${metrics.totalInputTokens.toLocaleString().padStart(10)}                         ║
║ Total Output Tokens:    ${metrics.totalOutputTokens.toLocaleString().padStart(10)}                         ║
║ Average Input Tokens:   ${Math.round(metrics.averageInputTokens).toLocaleString().padStart(10)}                         ║
║ Average Output Tokens:  ${Math.round(metrics.averageOutputTokens).toLocaleString().padStart(10)}                         ║
║                                                                ║
║ Total Cost:             $${metrics.totalCost.toFixed(4).padStart(9)}                         ║
║ Average Cost per Call:  $${metrics.averageCost.toFixed(4).padStart(9)}                         ║
╚════════════════════════════════════════════════════════════════╝
    `);
  }
}

// Singleton instance
let tokenCountingInstance: TokenCountingService | null = null;

/**
 * Get singleton token counting service instance
 */
export function getTokenCountingService(): TokenCountingService {
  if (!tokenCountingInstance) {
    tokenCountingInstance = new TokenCountingService();
  }
  return tokenCountingInstance;
}

export default getTokenCountingService;
