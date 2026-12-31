/**
 * Tool Executor
 * Executes tools by name with validated parameters
 */

import type { PrismaClient } from "@prisma/client";
import type {
    ToolExecutionContext,
    ToolExecutionResult,
    ToolCall,
    ToolCallResult,
    FindClausesParams,
    CalculateExposureParams,
    GetAnalysisSummaryParams,
} from "./types";
import {
    FindClausesParamsSchema,
    CalculateExposureParamsSchema,
    GetAnalysisSummaryParamsSchema,
} from "./types";
import { toolRegistry } from "./ToolRegistry";

// ========================================
// Tool Handler Type
// ========================================

type ToolHandler<T = unknown> = (
    params: Record<string, unknown>,
    context: ToolExecutionContext,
    prisma: PrismaClient
) => Promise<T>;

// ========================================
// Tool Executor Class
// ========================================

export class ToolExecutor {
    private handlers: Map<string, ToolHandler> = new Map();
    private prisma: PrismaClient;

    constructor(prisma: PrismaClient) {
        this.prisma = prisma;
        this.registerHandlers();
        console.log(`[ToolExecutor] Initialized with ${this.handlers.size} handlers`);
    }

    /**
     * Register all tool handlers
     */
    private registerHandlers(): void {
        this.handlers.set("find_clauses", this.handleFindClauses.bind(this));
        this.handlers.set("calculate_exposure", this.handleCalculateExposure.bind(this));
        this.handlers.set("get_analysis_summary", this.handleGetAnalysisSummary.bind(this));
        this.handlers.set("get_clause_details", this.handleGetClauseDetails.bind(this));
        this.handlers.set("count_clauses_by_risk", this.handleCountClausesByRisk.bind(this));
        this.handlers.set("get_negotiation_priorities", this.handleGetNegotiationPriorities.bind(this));
    }

    /**
     * Execute a single tool call
     */
    async execute(
        toolName: string,
        params: Record<string, unknown>,
        context: ToolExecutionContext
    ): Promise<ToolExecutionResult> {
        const startTime = Date.now();

        // Check if tool exists
        if (!toolRegistry.has(toolName)) {
            return {
                success: false,
                error: `Unknown tool: ${toolName}`,
                toolName,
                executionTimeMs: Date.now() - startTime,
            };
        }

        // Get handler
        const handler = this.handlers.get(toolName);
        if (!handler) {
            return {
                success: false,
                error: `No handler registered for tool: ${toolName}`,
                toolName,
                executionTimeMs: Date.now() - startTime,
            };
        }

        try {
            console.log(`[ToolExecutor] Executing ${toolName} with params:`, JSON.stringify(params).substring(0, 200));

            const data = await handler(params, context, this.prisma);

            const result: ToolExecutionResult = {
                success: true,
                data,
                toolName,
                executionTimeMs: Date.now() - startTime,
            };

            console.log(`[ToolExecutor] ${toolName} completed in ${result.executionTimeMs}ms`);
            return result;
        } catch (error) {
            console.error(`[ToolExecutor] ${toolName} failed:`, error);
            return {
                success: false,
                error: error instanceof Error ? error.message : "Unknown error",
                toolName,
                executionTimeMs: Date.now() - startTime,
            };
        }
    }

    /**
     * Execute multiple tool calls (from AI function calling)
     */
    async executeMany(
        toolCalls: ToolCall[],
        context: ToolExecutionContext
    ): Promise<ToolCallResult[]> {
        const results: ToolCallResult[] = [];

        for (const call of toolCalls) {
            const result = await this.execute(call.name, call.arguments, context);
            results.push({
                toolCallId: call.id,
                result,
            });
        }

        return results;
    }

    // ========================================
    // Tool Handlers
    // ========================================

    /**
     * Find clauses matching criteria
     */
    private async handleFindClauses(
        params: Record<string, unknown>,
        context: ToolExecutionContext,
        prisma: PrismaClient
    ): Promise<unknown> {
        const validated = FindClausesParamsSchema.parse(params);

        if (!context.analysisId) {
            throw new Error("analysisId is required for find_clauses");
        }

        // Build where clause
        const where: Record<string, unknown> = {
            analysisId: context.analysisId,
        };

        if (validated.riskLevel) {
            where.adjustedRiskLevel = validated.riskLevel;
        }

        if (validated.clauseType) {
            where.clauseType = validated.clauseType;
        }

        if (validated.minRiskScore !== undefined) {
            where.adjustedRiskScore = {
                ...(where.adjustedRiskScore as object || {}),
                gte: validated.minRiskScore,
            };
        }

        if (validated.maxRiskScore !== undefined) {
            where.adjustedRiskScore = {
                ...(where.adjustedRiskScore as object || {}),
                lte: validated.maxRiskScore,
            };
        }

        if (validated.hasNegotiationPoints) {
            where.negotiationPoints = { not: null };
        }

        const clauses = await prisma.clause.findMany({
            where,
            take: validated.limit,
            orderBy: { adjustedRiskScore: "desc" },
            select: {
                id: true,
                index: true,
                clauseType: true,
                heading: true,
                adjustedRiskLevel: true,
                adjustedRiskScore: true,
                llmExplanation: true,
            },
        });

        return {
            count: clauses.length,
            clauses,
        };
    }

    /**
     * Calculate financial exposure
     * Note: This is a simplified estimation based on risk scores
     * Full exposure calculation would require extractedParameters in the schema
     */
    private async handleCalculateExposure(
        params: Record<string, unknown>,
        context: ToolExecutionContext,
        prisma: PrismaClient
    ): Promise<unknown> {
        const validated = CalculateExposureParamsSchema.parse(params);

        if (!context.analysisId) {
            throw new Error("analysisId is required for calculate_exposure");
        }

        // Get clauses (all or specific IDs)
        const where: Record<string, unknown> = {
            analysisId: context.analysisId,
        };

        if (validated.clauseIds && validated.clauseIds.length > 0) {
            where.id = { in: validated.clauseIds };
        }

        const clauses = await prisma.clause.findMany({
            where,
            select: {
                id: true,
                clauseType: true,
                adjustedRiskLevel: true,
                adjustedRiskScore: true,
                negotiationPoints: true,
            },
        });

        // Calculate exposure based on risk levels
        // This is a simplified estimation - real implementation would parse extractedParameters
        const breakdown: Array<{ clauseType: string | null; riskLevel: string | null; exposureCategory: string }> = [];
        let highRiskCount = 0;
        let criticalIssuesCount = 0;

        for (const clause of clauses) {
            if (clause.adjustedRiskLevel === "high") {
                highRiskCount++;

                // Check if it's a particularly risky clause type
                if (clause.clauseType === "indemnity" ||
                    clause.clauseType === "liquidated_damages" ||
                    clause.clauseType === "termination") {
                    criticalIssuesCount++;
                    breakdown.push({
                        clauseType: clause.clauseType,
                        riskLevel: clause.adjustedRiskLevel,
                        exposureCategory: "critical",
                    });
                } else {
                    breakdown.push({
                        clauseType: clause.clauseType,
                        riskLevel: clause.adjustedRiskLevel,
                        exposureCategory: "high",
                    });
                }
            }
        }

        return {
            highRiskClauseCount: highRiskCount,
            criticalIssuesCount,
            totalClausesAnalyzed: clauses.length,
            exposureLevel: criticalIssuesCount > 2 ? "severe" : highRiskCount > 5 ? "high" : highRiskCount > 0 ? "moderate" : "low",
            breakdown,
            note: "Detailed financial exposure requires contract value and extracted clause parameters",
        };
    }

    /**
     * Get analysis summary
     */
    private async handleGetAnalysisSummary(
        params: Record<string, unknown>,
        context: ToolExecutionContext,
        prisma: PrismaClient
    ): Promise<unknown> {
        const validated = GetAnalysisSummaryParamsSchema.parse(params);

        if (!context.analysisId) {
            throw new Error("analysisId is required for get_analysis_summary");
        }

        const analysis = await prisma.analysis.findUnique({
            where: { id: context.analysisId },
            include: {
                contract: {
                    select: {
                        title: true,
                        gcName: true,
                        projectName: true,
                    },
                },
                _count: {
                    select: { clauses: true },
                },
            },
        });

        if (!analysis) {
            throw new Error(`Analysis not found: ${context.analysisId}`);
        }

        const result: Record<string, unknown> = {
            analysisId: analysis.id,
            status: analysis.status,
            contract: analysis.contract,
            overallRiskLevel: analysis.overallRiskLevel,
            overallRiskScore: analysis.overallRiskScore,
            escalationLevel: analysis.escalationLevel,
            clauseCount: analysis._count.clauses,
            summaryText: analysis.summaryText,
        };

        if (validated.includeClauseBreakdown) {
            const clauseBreakdown = await prisma.clause.groupBy({
                by: ["adjustedRiskLevel"],
                where: { analysisId: context.analysisId },
                _count: true,
            });
            result.clauseBreakdown = clauseBreakdown;
        }

        if (validated.includeRecommendations) {
            const topClauses = await prisma.clause.findMany({
                where: {
                    analysisId: context.analysisId,
                    adjustedRiskLevel: "high",
                },
                take: 5,
                orderBy: { adjustedRiskScore: "desc" },
                select: {
                    id: true,
                    clauseType: true,
                    llmExplanation: true,
                },
            });
            result.topRiskClauses = topClauses;
        }

        return result;
    }

    /**
     * Get clause details
     */
    private async handleGetClauseDetails(
        params: Record<string, unknown>,
        context: ToolExecutionContext,
        prisma: PrismaClient
    ): Promise<unknown> {
        const clauseId = params.clauseId as string;
        if (!clauseId) {
            throw new Error("clauseId is required");
        }

        const clause = await prisma.clause.findUnique({
            where: { id: clauseId },
        });

        if (!clause) {
            throw new Error(`Clause not found: ${clauseId}`);
        }

        // Verify access
        const analysis = await prisma.analysis.findUnique({
            where: { id: clause.analysisId },
            select: { contract: { select: { organizationId: true } } },
        });

        if (analysis?.contract.organizationId !== context.organizationId) {
            throw new Error("Access denied to this clause");
        }

        return clause;
    }

    /**
     * Count clauses by risk level
     */
    private async handleCountClausesByRisk(
        _params: Record<string, unknown>,
        context: ToolExecutionContext,
        prisma: PrismaClient
    ): Promise<unknown> {
        if (!context.analysisId) {
            throw new Error("analysisId is required for count_clauses_by_risk");
        }

        const counts = await prisma.clause.groupBy({
            by: ["adjustedRiskLevel"],
            where: { analysisId: context.analysisId },
            _count: true,
        });

        const result = {
            high: 0,
            medium: 0,
            low: 0,
            total: 0,
        };

        for (const item of counts) {
            if (item.adjustedRiskLevel === "high") result.high = item._count;
            else if (item.adjustedRiskLevel === "medium") result.medium = item._count;
            else if (item.adjustedRiskLevel === "low") result.low = item._count;
            result.total += item._count;
        }

        return result;
    }

    /**
     * Get negotiation priorities
     */
    private async handleGetNegotiationPriorities(
        params: Record<string, unknown>,
        context: ToolExecutionContext,
        prisma: PrismaClient
    ): Promise<unknown> {
        const limit = (params.limit as number) || 10;

        if (!context.analysisId) {
            throw new Error("analysisId is required for get_negotiation_priorities");
        }

        const clauses = await prisma.clause.findMany({
            where: {
                analysisId: context.analysisId,
                negotiationPoints: { not: null },
            },
            orderBy: { adjustedRiskScore: "desc" },
            take: limit,
            select: {
                id: true,
                index: true,
                clauseType: true,
                heading: true,
                adjustedRiskLevel: true,
                adjustedRiskScore: true,
                negotiationPoints: true,
            },
        });

        return {
            count: clauses.length,
            priorities: clauses.map((c, i) => ({
                rank: i + 1,
                ...c,
            })),
        };
    }
}

// Factory function to create executor with Prisma
export function createToolExecutor(prisma: PrismaClient): ToolExecutor {
    return new ToolExecutor(prisma);
}
