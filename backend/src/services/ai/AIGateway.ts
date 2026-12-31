/**
 * AI Gateway
 * Unified AI interface with model routing, caching, cost tracking, and fallbacks
 *
 * This is the single entry point for all AI operations in the application.
 * It handles:
 * - Intelligent model selection based on task type
 * - Automatic fallback chains when models fail
 * - Response caching to reduce costs
 * - Token usage and cost tracking
 * - Request timeouts
 */

import OpenAI from "openai";
import { z } from "zod";
import type {
    AIModel,
    AIProvider,
    AIRequest,
    AIResponse,
    AITaskContext,
    CostSummary,
    IAIGateway,
    ModelConfig,
    TokenUsage,
} from "./types";
import { MODEL_CONFIGS } from "./types";
import { modelRouter, type ModelSelection } from "./ModelRouter";
import { costTracker } from "./CostTracker";
import { aiCache } from "./AICache";
import prisma from "../../db/client";
import { getEventService, type EventService } from "./learning/EventService";

// ========================================
// Provider Clients
// ========================================

let openaiClient: OpenAI | null = null;

function getOpenAIClient(): OpenAI {
    if (!openaiClient) {
        const apiKey = process.env.OPENAI_API_KEY;
        if (!apiKey) {
            throw new Error("OPENAI_API_KEY not configured");
        }
        openaiClient = new OpenAI({ apiKey });
    }
    return openaiClient;
}

// TODO: Add Anthropic and Google clients when implementing those providers
// function getAnthropicClient(): Anthropic { ... }
// function getGoogleClient(): GoogleAI { ... }

// ========================================
// AI Gateway Implementation
// ========================================

export class AIGateway implements IAIGateway {
    private defaultOrganizationId = "system";
    private eventService: EventService;

    constructor() {
        this.eventService = getEventService(prisma);
    }

    /**
     * Execute an AI request with automatic model selection, caching, and cost tracking
     */
    async execute<T = string>(request: AIRequest): Promise<AIResponse<T>> {
        const startTime = Date.now();

        // Check cache first
        if (request.cacheKey) {
            const cacheKey = aiCache.generateKey({
                systemPrompt: request.systemPrompt,
                userPrompt: request.userPrompt,
                responseFormat: request.responseFormat,
            });

            const cached = aiCache.get<T>(cacheKey);
            if (cached) {
                // Log cache hit event
                this.eventService.recordCacheHit(
                    {
                        organizationId: request.task.organizationId || this.defaultOrganizationId,
                        analysisId: request.task.analysisId,
                    },
                    { model: cached.model, cacheKey }
                );

                return {
                    data: cached.data,
                    model: cached.model,
                    usage: { inputTokens: 0, outputTokens: 0, totalTokens: 0, estimatedCost: 0 },
                    cached: true,
                    latencyMs: Date.now() - startTime,
                };
            }
        }

        // Select model
        const selection = modelRouter.selectModel(request.task);
        console.log(
            `[AIGateway] Selected ${selection.model} for ${request.task.type} task: ${selection.reason}`
        );

        // Execute with fallback chain
        const attemptedModels: AIModel[] = [];
        let lastError: Error | null = null;

        let currentModel = selection.model;
        while (currentModel) {
            attemptedModels.push(currentModel);

            try {
                const result = await this.executeWithModel<T>(
                    request,
                    currentModel,
                    MODEL_CONFIGS[currentModel]
                );

                // Track cost
                costTracker.recordUsage({
                    organizationId: request.task.organizationId || this.defaultOrganizationId,
                    analysisId: request.task.analysisId,
                    model: currentModel,
                    taskType: request.task.type,
                    inputTokens: result.usage.inputTokens,
                    outputTokens: result.usage.outputTokens,
                });

                // Cache response
                if (request.cacheKey || request.cacheTtlSeconds) {
                    const cacheKey = aiCache.generateKey({
                        systemPrompt: request.systemPrompt,
                        userPrompt: request.userPrompt,
                        responseFormat: request.responseFormat,
                    });
                    aiCache.set(cacheKey, result.data, currentModel, request.cacheTtlSeconds);
                }

                // Log successful model call event
                const latencyMs = Date.now() - startTime;
                this.eventService.recordModelCall(
                    {
                        organizationId: request.task.organizationId || this.defaultOrganizationId,
                        analysisId: request.task.analysisId,
                    },
                    {
                        model: currentModel,
                        inputTokens: result.usage.inputTokens,
                        outputTokens: result.usage.outputTokens,
                        cost: result.usage.estimatedCost,
                        latencyMs,
                    }
                );

                return {
                    ...result,
                    cached: false,
                    latencyMs,
                };
            } catch (error) {
                lastError = error as Error;
                console.error(
                    `[AIGateway] ${currentModel} failed: ${lastError.message}. Trying fallback...`
                );

                // Log error event
                this.eventService.recordError(
                    {
                        organizationId: request.task.organizationId || this.defaultOrganizationId,
                        analysisId: request.task.analysisId,
                    },
                    {
                        error: lastError.message,
                        model: currentModel,
                        stack: lastError.stack,
                    }
                );

                // Get next fallback
                const nextModel = modelRouter.getNextFallback(selection.model, attemptedModels);
                if (nextModel) {
                    // Log fallback event
                    this.eventService.recordFallback(
                        {
                            organizationId: request.task.organizationId || this.defaultOrganizationId,
                            analysisId: request.task.analysisId,
                        },
                        {
                            fromModel: currentModel,
                            toModel: nextModel,
                            reason: lastError.message,
                        }
                    );
                    currentModel = nextModel;
                } else {
                    break;
                }
            }
        }

        // All models failed
        throw new Error(
            `All AI models failed. Attempted: ${attemptedModels.join(", ")}. Last error: ${lastError?.message}`
        );
    }

    /**
     * Execute request with a specific model
     */
    private async executeWithModel<T>(
        request: AIRequest,
        model: AIModel,
        config: ModelConfig
    ): Promise<{ data: T; model: AIModel; usage: TokenUsage }> {
        switch (config.provider) {
            case "openai":
                return this.executeOpenAI<T>(request, model, config);
            case "anthropic":
                return this.executeAnthropic<T>(request, model, config);
            case "google":
                return this.executeGoogle<T>(request, model, config);
            default:
                throw new Error(`Unsupported provider: ${config.provider}`);
        }
    }

    /**
     * Execute with OpenAI
     */
    private async executeOpenAI<T>(
        request: AIRequest,
        model: AIModel,
        config: ModelConfig
    ): Promise<{ data: T; model: AIModel; usage: TokenUsage }> {
        const client = getOpenAIClient();

        const messages: OpenAI.ChatCompletionMessageParam[] = [
            { role: "system", content: request.systemPrompt },
            { role: "user", content: request.userPrompt },
        ];

        // Create abort controller for timeout
        const controller = new AbortController();
        const timeoutId = setTimeout(() => controller.abort(), config.timeoutMs);

        try {
            const completion = await client.chat.completions.create(
                {
                    model: model,
                    messages,
                    max_tokens: config.maxTokens,
                    temperature: config.temperature,
                    response_format:
                        request.responseFormat === "json"
                            ? { type: "json_object" }
                            : { type: "text" },
                },
                { signal: controller.signal }
            );

            clearTimeout(timeoutId);

            const content = completion.choices[0]?.message?.content || "";
            const usage = costTracker.calculateUsage(
                model,
                completion.usage?.prompt_tokens || 0,
                completion.usage?.completion_tokens || 0
            );

            // Parse JSON if requested
            let data: T;
            if (request.responseFormat === "json") {
                try {
                    data = JSON.parse(content) as T;
                } catch {
                    throw new Error(`Failed to parse JSON response: ${content.substring(0, 100)}`);
                }
            } else {
                data = content as T;
            }

            return { data, model, usage };
        } finally {
            clearTimeout(timeoutId);
        }
    }

    /**
     * Execute with Anthropic (Claude)
     * TODO: Implement when Anthropic SDK is added
     */
    private async executeAnthropic<T>(
        request: AIRequest,
        model: AIModel,
        config: ModelConfig
    ): Promise<{ data: T; model: AIModel; usage: TokenUsage }> {
        // Placeholder - requires @anthropic-ai/sdk package
        throw new Error(
            "Anthropic provider not yet implemented. Please set ANTHROPIC_API_KEY and install @anthropic-ai/sdk"
        );
    }

    /**
     * Execute with Google (Gemini)
     * TODO: Implement when Google AI SDK is added
     */
    private async executeGoogle<T>(
        request: AIRequest,
        model: AIModel,
        config: ModelConfig
    ): Promise<{ data: T; model: AIModel; usage: TokenUsage }> {
        // Placeholder - requires @google/generative-ai package
        throw new Error(
            "Google AI provider not yet implemented. Please set GOOGLE_AI_API_KEY and install @google/generative-ai"
        );
    }

    /**
     * Get cost summary for an organization
     */
    async getCostSummary(
        organizationId: string,
        startDate?: Date,
        endDate?: Date
    ): Promise<CostSummary> {
        return costTracker.getCostSummary(organizationId, startDate, endDate);
    }

    /**
     * Clear cache for a specific pattern or all
     */
    async clearCache(pattern?: string): Promise<void> {
        aiCache.clear(pattern);
    }

    /**
     * Check gateway health
     */
    async healthCheck(): Promise<{
        healthy: boolean;
        providers: Record<AIProvider, boolean>;
    }> {
        const providers: Record<AIProvider, boolean> = {
            openai: false,
            anthropic: false,
            google: false,
        };

        // Check OpenAI
        try {
            if (process.env.OPENAI_API_KEY) {
                const client = getOpenAIClient();
                await client.models.list();
                providers.openai = true;
            }
        } catch (e) {
            console.error("[AIGateway] OpenAI health check failed:", e);
        }

        // TODO: Check Anthropic and Google when implemented

        const healthy = Object.values(providers).some((v) => v);

        return { healthy, providers };
    }
}

// Export singleton instance
export const aiGateway = new AIGateway();

// ========================================
// Convenience Functions
// ========================================

/**
 * Quick classification task
 */
export async function classify<T>(
    systemPrompt: string,
    userPrompt: string,
    options?: {
        organizationId?: string;
        analysisId?: string;
        cache?: boolean;
    }
): Promise<T> {
    const response = await aiGateway.execute<T>({
        task: {
            type: "classification",
            complexity: "low",
            organizationId: options?.organizationId,
            analysisId: options?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "json",
        cacheKey: options?.cache ? "auto" : undefined,
    });
    return response.data;
}

/**
 * Quick analysis task
 */
export async function analyze<T>(
    systemPrompt: string,
    userPrompt: string,
    options?: {
        complexity?: "low" | "medium" | "high";
        organizationId?: string;
        analysisId?: string;
    }
): Promise<T> {
    const response = await aiGateway.execute<T>({
        task: {
            type: "analysis",
            complexity: options?.complexity || "medium",
            organizationId: options?.organizationId,
            analysisId: options?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "json",
    });
    return response.data;
}

/**
 * Quick generation task
 */
export async function generate(
    systemPrompt: string,
    userPrompt: string,
    options?: {
        complexity?: "low" | "medium" | "high";
        organizationId?: string;
        analysisId?: string;
    }
): Promise<string> {
    const response = await aiGateway.execute<string>({
        task: {
            type: "generation",
            complexity: options?.complexity || "medium",
            organizationId: options?.organizationId,
            analysisId: options?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "text",
    });
    return response.data;
}

/**
 * Quick summarization task
 */
export async function summarize(
    systemPrompt: string,
    userPrompt: string,
    options?: {
        organizationId?: string;
        analysisId?: string;
    }
): Promise<string> {
    const response = await aiGateway.execute<string>({
        task: {
            type: "summarization",
            complexity: "medium",
            organizationId: options?.organizationId,
            analysisId: options?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "text",
    });
    return response.data;
}
