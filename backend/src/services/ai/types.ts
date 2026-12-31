/**
 * AI Gateway Types
 * Shared type definitions for the AI Gateway layer
 */

import type { RiskLevel } from "@subscore/common";

// ========================================
// Model Configuration
// ========================================

export type AIProvider = "openai" | "anthropic" | "google";

export type AIModel =
  | "gpt-4o"
  | "gpt-4o-mini"
  | "gpt-4-turbo"
  | "claude-3-opus"
  | "claude-3-sonnet"
  | "gemini-pro";

export interface ModelConfig {
  provider: AIProvider;
  model: AIModel;
  maxTokens: number;
  temperature: number;
  costPer1kInput: number;
  costPer1kOutput: number;
  timeoutMs: number;
}

export const MODEL_CONFIGS: Record<AIModel, ModelConfig> = {
  "gpt-4o": {
    provider: "openai",
    model: "gpt-4o",
    maxTokens: 4096,
    temperature: 0.3,
    costPer1kInput: 0.005,
    costPer1kOutput: 0.015,
    timeoutMs: 60000,
  },
  "gpt-4o-mini": {
    provider: "openai",
    model: "gpt-4o-mini",
    maxTokens: 4096,
    temperature: 0.3,
    costPer1kInput: 0.00015,
    costPer1kOutput: 0.0006,
    timeoutMs: 30000,
  },
  "gpt-4-turbo": {
    provider: "openai",
    model: "gpt-4-turbo",
    maxTokens: 4096,
    temperature: 0.3,
    costPer1kInput: 0.01,
    costPer1kOutput: 0.03,
    timeoutMs: 90000,
  },
  "claude-3-opus": {
    provider: "anthropic",
    model: "claude-3-opus",
    maxTokens: 4096,
    temperature: 0.3,
    costPer1kInput: 0.015,
    costPer1kOutput: 0.075,
    timeoutMs: 90000,
  },
  "claude-3-sonnet": {
    provider: "anthropic",
    model: "claude-3-sonnet",
    maxTokens: 4096,
    temperature: 0.3,
    costPer1kInput: 0.003,
    costPer1kOutput: 0.015,
    timeoutMs: 60000,
  },
  "gemini-pro": {
    provider: "google",
    model: "gemini-pro",
    maxTokens: 4096,
    temperature: 0.3,
    costPer1kInput: 0.00025,
    costPer1kOutput: 0.0005,
    timeoutMs: 30000,
  },
};

// ========================================
// Task Types for Model Selection
// ========================================

export type AITaskType =
  | "classification" // Clause typing, simple categorization
  | "extraction" // Data extraction from documents
  | "analysis" // Risk assessment, complex reasoning
  | "generation" // Text generation, recommendations
  | "summarization" // Executive summaries
  | "conversation" // Chat/dialog
  | "vision"; // Image analysis

export interface AITaskContext {
  type: AITaskType;
  complexity: "low" | "medium" | "high";
  inputTokens?: number;
  requiresStructuredOutput?: boolean;
  organizationId?: string;
  analysisId?: string;
}

// ========================================
// Request/Response Types
// ========================================

export interface AIRequest {
  task: AITaskContext;
  systemPrompt: string;
  userPrompt: string;
  responseFormat?: "text" | "json";
  jsonSchema?: object;
  cacheKey?: string;
  cacheTtlSeconds?: number;
}

export interface AIResponse<T = string> {
  data: T;
  model: AIModel;
  usage: TokenUsage;
  cached: boolean;
  latencyMs: number;
}

export interface TokenUsage {
  inputTokens: number;
  outputTokens: number;
  totalTokens: number;
  estimatedCost: number;
}

// ========================================
// Cost Tracking
// ========================================

export interface CostRecord {
  id: string;
  organizationId: string;
  analysisId?: string;
  model: AIModel;
  taskType: AITaskType;
  inputTokens: number;
  outputTokens: number;
  estimatedCost: number;
  timestamp: Date;
}

export interface CostSummary {
  organizationId: string;
  totalCost: number;
  totalTokens: number;
  byModel: Record<AIModel, { cost: number; tokens: number }>;
  byTaskType: Record<AITaskType, { cost: number; tokens: number }>;
  period: { start: Date; end: Date };
}

// ========================================
// Cache Types
// ========================================

export interface CacheEntry<T = string> {
  data: T;
  model: AIModel;
  createdAt: Date;
  expiresAt: Date;
  hitCount: number;
}

// ========================================
// Gateway Interface
// ========================================

export interface IAIGateway {
  /**
   * Execute an AI request with automatic model selection, caching, and cost tracking
   */
  execute<T = string>(request: AIRequest): Promise<AIResponse<T>>;

  /**
   * Get cost summary for an organization
   */
  getCostSummary(
    organizationId: string,
    startDate?: Date,
    endDate?: Date
  ): Promise<CostSummary>;

  /**
   * Clear cache for a specific key or pattern
   */
  clearCache(pattern?: string): Promise<void>;

  /**
   * Check gateway health
   */
  healthCheck(): Promise<{ healthy: boolean; providers: Record<AIProvider, boolean> }>;
}
