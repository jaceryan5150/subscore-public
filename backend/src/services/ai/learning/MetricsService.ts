/**
 * Model Metrics Service
 * Aggregates and tracks AI model performance over time
 */

import type { PrismaClient, Prisma } from "@prisma/client";

// ========================================
// Types
// ========================================

export interface MetricsInput {
    model: string;
    taskType: string;
    promptVersion?: string;
    organizationId?: string;
    inputTokens: number;
    outputTokens: number;
    cost: number;
    latencyMs: number;
    success: boolean;
    cached?: boolean;
    fallback?: boolean;
    humanOverride?: boolean;
    feedbackScore?: number;
}

export interface MetricsSummary {
    model: string;
    taskType: string;
    date: Date;
    callCount: number;
    totalCost: number;
    avgLatencyMs: number;
    successRate: number;
    cacheHitRate: number;
    humanOverrideRate: number;
}

// ========================================
// Metrics Service
// ========================================

export class MetricsService {
    private prisma: PrismaClient;
    private metricsBuffer: Map<string, MetricsInput[]> = new Map();
    private flushInterval: NodeJS.Timeout | null = null;
    private readonly FLUSH_INTERVAL_MS = 60000; // 1 minute

    constructor(prisma: PrismaClient) {
        this.prisma = prisma;
        this.startAutoFlush();
    }

    /**
     * Record a metric point
     */
    record(input: MetricsInput): void {
        const today = new Date();
        today.setHours(0, 0, 0, 0);

        const key = `${today.toISOString()}_${input.model}_${input.taskType}_${input.promptVersion || "default"}_${input.organizationId || "global"}`;

        if (!this.metricsBuffer.has(key)) {
            this.metricsBuffer.set(key, []);
        }
        this.metricsBuffer.get(key)!.push(input);
    }

    /**
     * Flush buffered metrics to database (aggregated)
     */
    async flush(): Promise<void> {
        if (this.metricsBuffer.size === 0) return;

        const buffer = new Map(this.metricsBuffer);
        this.metricsBuffer.clear();

        for (const [key, points] of buffer) {
            const [dateStr, model, taskType, promptVersion, orgId] = key.split("_");
            const date = new Date(dateStr);

            // Calculate aggregates
            const callCount = points.length;
            const totalInputTokens = points.reduce((sum, p) => sum + p.inputTokens, 0);
            const totalOutputTokens = points.reduce((sum, p) => sum + p.outputTokens, 0);
            const totalCost = points.reduce((sum, p) => sum + p.cost, 0);
            const latencies = points.map(p => p.latencyMs).sort((a, b) => a - b);
            const avgLatencyMs = latencies.reduce((sum, l) => sum + l, 0) / callCount;
            const p50LatencyMs = latencies[Math.floor(callCount * 0.5)];
            const p95LatencyMs = latencies[Math.floor(callCount * 0.95)];
            const p99LatencyMs = latencies[Math.floor(callCount * 0.99)];
            const errorCount = points.filter(p => !p.success).length;
            const cacheHitCount = points.filter(p => p.cached).length;
            const fallbackCount = points.filter(p => p.fallback).length;
            const overrideCount = points.filter(p => p.humanOverride).length;
            const humanOverrideRate = overrideCount / callCount;
            const feedbackScores = points.filter(p => p.feedbackScore != null).map(p => p.feedbackScore!);
            const feedbackScoreAvg = feedbackScores.length > 0
                ? feedbackScores.reduce((sum, s) => sum + s, 0) / feedbackScores.length
                : null;

            try {
                await this.prisma.modelMetrics.upsert({
                    where: {
                        date_model_taskType_promptVersion_organizationId: {
                            date,
                            model,
                            taskType,
                            promptVersion: promptVersion === "default" ? null : promptVersion,
                            organizationId: orgId === "global" ? null : orgId,
                        },
                    },
                    create: {
                        date,
                        model,
                        taskType,
                        promptVersion: promptVersion === "default" ? null : promptVersion,
                        organizationId: orgId === "global" ? null : orgId,
                        callCount,
                        totalInputTokens,
                        totalOutputTokens,
                        totalCost,
                        avgLatencyMs,
                        p50LatencyMs,
                        p95LatencyMs,
                        p99LatencyMs,
                        errorCount,
                        cacheHitCount,
                        fallbackCount,
                        humanOverrideRate,
                        feedbackScoreAvg,
                    },
                    update: {
                        callCount: { increment: callCount },
                        totalInputTokens: { increment: totalInputTokens },
                        totalOutputTokens: { increment: totalOutputTokens },
                        totalCost: { increment: totalCost },
                        // Re-calculate averages would require more complex logic
                        // For simplicity, we just update the counts
                        errorCount: { increment: errorCount },
                        cacheHitCount: { increment: cacheHitCount },
                        fallbackCount: { increment: fallbackCount },
                    },
                });
            } catch (error) {
                console.error("[MetricsService] Failed to flush metrics:", error);
                // Put back in buffer for retry
                for (const point of points) {
                    this.record(point);
                }
            }
        }

        console.log(`[MetricsService] Flushed ${buffer.size} metric aggregations`);
    }

    /**
     * Get metrics summary for dashboard
     */
    async getSummary(
        days: number = 7,
        organizationId?: string
    ): Promise<MetricsSummary[]> {
        const startDate = new Date();
        startDate.setDate(startDate.getDate() - days);
        startDate.setHours(0, 0, 0, 0);

        const metrics = await this.prisma.modelMetrics.findMany({
            where: {
                date: { gte: startDate },
                organizationId: organizationId || null,
            },
            orderBy: { date: "desc" },
        });

        return metrics.map(m => ({
            model: m.model,
            taskType: m.taskType,
            date: m.date,
            callCount: m.callCount,
            totalCost: m.totalCost,
            avgLatencyMs: m.avgLatencyMs || 0,
            successRate: 1 - (m.errorCount / m.callCount),
            cacheHitRate: m.cacheHitCount / m.callCount,
            humanOverrideRate: m.humanOverrideRate || 0,
        }));
    }

    /**
     * Get cost breakdown by model
     */
    async getCostByModel(
        startDate: Date,
        endDate: Date,
        organizationId?: string
    ): Promise<Record<string, number>> {
        const metrics = await this.prisma.modelMetrics.groupBy({
            by: ["model"],
            where: {
                date: { gte: startDate, lte: endDate },
                organizationId: organizationId || null,
            },
            _sum: { totalCost: true },
        });

        return Object.fromEntries(
            metrics.map(m => [m.model, m._sum.totalCost || 0])
        );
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
     * Shutdown - flush remaining metrics
     */
    async shutdown(): Promise<void> {
        if (this.flushInterval) {
            clearInterval(this.flushInterval);
        }
        await this.flush();
    }
}

// Factory function
export function createMetricsService(prisma: PrismaClient): MetricsService {
    return new MetricsService(prisma);
}
