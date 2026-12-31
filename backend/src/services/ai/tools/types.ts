/**
 * Tool Types
 * Type definitions for the Tool Execution Framework
 */

import { z } from "zod";

// ========================================
// Tool Definition Types
// ========================================

export type ToolCategory =
    | "query"      // Read data (clauses, analyses, contracts)
    | "calculate"  // Compute values (exposure, scores)
    | "generate"   // Create content (reports, summaries)
    | "action";    // Perform actions (update status, notify)

export interface ToolParameter {
    name: string;
    type: "string" | "number" | "boolean" | "array" | "object";
    description: string;
    required: boolean;
    enum?: string[];
    default?: unknown;
}

export interface ToolDefinition {
    name: string;
    description: string;
    category: ToolCategory;
    parameters: ToolParameter[];
    // For OpenAI function calling format
    openAISchema: {
        type: "function";
        function: {
            name: string;
            description: string;
            parameters: {
                type: "object";
                properties: Record<string, unknown>;
                required: string[];
            };
        };
    };
}

// ========================================
// Tool Execution Context
// ========================================

export interface ToolExecutionContext {
    organizationId: string;
    userId: string;
    analysisId?: string;
    contractId?: string;
}

export interface ToolExecutionResult<T = unknown> {
    success: boolean;
    data?: T;
    error?: string;
    toolName: string;
    executionTimeMs: number;
}

// ========================================
// Tool Call Types (from AI)
// ========================================

export interface ToolCall {
    id: string;
    name: string;
    arguments: Record<string, unknown>;
}

export interface ToolCallResult {
    toolCallId: string;
    result: ToolExecutionResult;
}

// ========================================
// Zod Schemas for Tool Parameters
// ========================================

export const FindClausesParamsSchema = z.object({
    riskLevel: z.enum(["low", "medium", "high"]).optional(),
    clauseType: z.string().optional(),
    minRiskScore: z.number().min(0).max(100).optional(),
    maxRiskScore: z.number().min(0).max(100).optional(),
    hasNegotiationPoints: z.boolean().optional(),
    limit: z.number().min(1).max(100).default(20),
});

export const CalculateExposureParamsSchema = z.object({
    clauseIds: z.array(z.string()).optional(),
    includeAll: z.boolean().default(false),
});

export const GenerateReportParamsSchema = z.object({
    format: z.enum(["summary", "detailed", "executive"]).default("summary"),
    sections: z.array(z.string()).optional(),
});

export const GetAnalysisSummaryParamsSchema = z.object({
    includeClauseBreakdown: z.boolean().default(false),
    includeRecommendations: z.boolean().default(true),
});

export const CompareContractsParamsSchema = z.object({
    contractId1: z.string(),
    contractId2: z.string(),
    focusAreas: z.array(z.string()).optional(),
});

// Export param types
export type FindClausesParams = z.infer<typeof FindClausesParamsSchema>;
export type CalculateExposureParams = z.infer<typeof CalculateExposureParamsSchema>;
export type GenerateReportParams = z.infer<typeof GenerateReportParamsSchema>;
export type GetAnalysisSummaryParams = z.infer<typeof GetAnalysisSummaryParamsSchema>;
export type CompareContractsParams = z.infer<typeof CompareContractsParamsSchema>;
