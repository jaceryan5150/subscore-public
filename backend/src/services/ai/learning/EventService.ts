/**
 * Event Service
 * Records AI events for audit trail and learning system
 */

import type { PrismaClient, Prisma } from "@prisma/client";
import { randomUUID } from "crypto";

// ========================================
// Event Types
// ========================================

export type AIEventType =
    | "model_call"
    | "classification"
    | "risk_assessment"
    | "negotiation_gen"
    | "summarization"
    | "cache_hit"
    | "fallback"
    | "error"
    | "human_override"
    | "feedback"
    | "tool_call";

export interface EventContext {
    organizationId: string;
    analysisId?: string;
    clauseId?: string;
    userId?: string;
    correlationId?: string;
    parentEventId?: string;
}

export interface ModelCallData {
    model: string;
    promptVersion?: string;
    inputTokens: number;
    outputTokens: number;
    cost: number;
    latencyMs: number;
    cached?: boolean;
}

export interface ClassificationData {
    clauseType: string;
    subType?: string;
    confidence: number;
    reasoning?: string;
}

export interface HumanOverrideData {
    field: string;
    oldValue: unknown;
    newValue: unknown;
    reason?: string;
}

export interface FeedbackData {
    feedbackType: string;
    rating?: number;
    comment?: string;
    accepted?: boolean;
}

// ========================================
// Event Service Class
// ========================================

export class EventService {
    private prisma: PrismaClient;
    private buffer: Array<Prisma.AIEventCreateInput> = [];
    private flushInterval: NodeJS.Timeout | null = null;
    private readonly FLUSH_INTERVAL_MS = 5000;
    private readonly BUFFER_SIZE = 100;

    constructor(prisma: PrismaClient) {
        this.prisma = prisma;
        this.startAutoFlush();
    }

    /**
     * Record a model call event
     */
    recordModelCall(
        context: EventContext,
        data: ModelCallData
    ): string {
        return this.record(context, "model_call", data, {
            modelUsed: data.model,
            promptVersion: data.promptVersion,
            latencyMs: data.latencyMs,
            tokensCost: data.cost,
        });
    }

    /**
     * Record a classification result
     */
    recordClassification(
        context: EventContext,
        data: ClassificationData
    ): string {
        return this.record(context, "classification", data);
    }

    /**
     * Record a human override
     */
    recordHumanOverride(
        context: EventContext,
        data: HumanOverrideData
    ): string {
        return this.record(context, "human_override", data);
    }

    /**
     * Record user feedback
     */
    recordFeedback(
        context: EventContext,
        data: FeedbackData
    ): string {
        return this.record(context, "feedback", data);
    }

    /**
     * Record a cache hit
     */
    recordCacheHit(
        context: EventContext,
        data: { model: string; cacheKey: string }
    ): string {
        return this.record(context, "cache_hit", data, {
            modelUsed: data.model,
        });
    }

    /**
     * Record a fallback event
     */
    recordFallback(
        context: EventContext,
        data: { fromModel: string; toModel: string; reason: string }
    ): string {
        return this.record(context, "fallback", data, {
            modelUsed: data.toModel,
        });
    }

    /**
     * Record an error
     */
    recordError(
        context: EventContext,
        data: { error: string; model?: string; stack?: string }
    ): string {
        return this.record(context, "error", data, {
            modelUsed: data.model,
        });
    }

    /**
     * Record a tool call
     */
    recordToolCall(
        context: EventContext,
        data: { toolName: string; params: Record<string, unknown>; result: unknown; latencyMs: number }
    ): string {
        return this.record(context, "tool_call", data, {
            latencyMs: data.latencyMs,
        });
    }

    /**
     * Core record method
     */
    private record(
        context: EventContext,
        eventType: AIEventType,
        eventData: Record<string, unknown>,
        extras?: {
            modelUsed?: string;
            promptVersion?: string;
            latencyMs?: number;
            tokensCost?: number;
        }
    ): string {
        const id = randomUUID();

        const event: Prisma.AIEventCreateInput = {
            id,
            organizationId: context.organizationId,
            analysisId: context.analysisId,
            clauseId: context.clauseId,
            userId: context.userId,
            eventType,
            eventData: eventData as Prisma.InputJsonValue,
            modelUsed: extras?.modelUsed,
            promptVersion: extras?.promptVersion,
            latencyMs: extras?.latencyMs,
            tokensCost: extras?.tokensCost,
            parentEventId: context.parentEventId,
            correlationId: context.correlationId || randomUUID(),
        };

        this.buffer.push(event);

        // Flush if buffer is full
        if (this.buffer.length >= this.BUFFER_SIZE) {
            this.flush();
        }

        return id;
    }

    /**
     * Flush buffered events to database
     */
    async flush(): Promise<void> {
        if (this.buffer.length === 0) return;

        const events = [...this.buffer];
        this.buffer = [];

        try {
            await this.prisma.aIEvent.createMany({
                data: events,
            });
            console.log(`[EventService] Flushed ${events.length} events`);
        } catch (error) {
            // Put events back in buffer on failure
            this.buffer.unshift(...events);
            console.error("[EventService] Failed to flush events:", error);
        }
    }

    /**
     * Start auto-flush timer
     */
    private startAutoFlush(): void {
        this.flushInterval = setInterval(() => {
            this.flush();
        }, this.FLUSH_INTERVAL_MS);
    }

    /**
     * Stop auto-flush and flush remaining events
     */
    async shutdown(): Promise<void> {
        if (this.flushInterval) {
            clearInterval(this.flushInterval);
        }
        await this.flush();
    }

    /**
     * Query events for debugging (time-travel)
     */
    async getEventsByAnalysis(
        analysisId: string,
        options?: { eventType?: string; limit?: number }
    ) {
        return this.prisma.aIEvent.findMany({
            where: {
                analysisId,
                eventType: options?.eventType,
            },
            orderBy: { occurredAt: "asc" },
            take: options?.limit || 100,
        });
    }

    /**
     * Query events by correlation ID (trace a request)
     */
    async getEventsByCorrelation(correlationId: string) {
        return this.prisma.aIEvent.findMany({
            where: { correlationId },
            orderBy: { occurredAt: "asc" },
        });
    }

    /**
     * Get event chain (follow parentEventId)
     */
    async getEventChain(eventId: string): Promise<unknown[]> {
        const events: unknown[] = [];
        let currentId: string | null = eventId;

        while (currentId) {
            const event = await this.prisma.aIEvent.findUnique({
                where: { id: currentId },
            });

            if (!event) break;
            events.unshift(event);
            currentId = event.parentEventId;
        }

        return events;
    }
}

// Factory function
let eventServiceInstance: EventService | null = null;

export function getEventService(prisma: PrismaClient): EventService {
    if (!eventServiceInstance) {
        eventServiceInstance = new EventService(prisma);
    }
    return eventServiceInstance;
}
