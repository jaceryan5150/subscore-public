/**
 * Cost Tracker
 * Tracks AI token usage and costs per organization
 */

import type {
    AIModel,
    AITaskType,
    CostRecord,
    CostSummary,
    TokenUsage,
    MODEL_CONFIGS,
} from "./types";

// In-memory storage for development
// TODO: Move to database for production persistence
const costRecords: CostRecord[] = [];

export class CostTracker {
    private records: CostRecord[] = costRecords;

    /**
     * Record token usage for an AI call
     */
    recordUsage(params: {
        organizationId: string;
        analysisId?: string;
        model: AIModel;
        taskType: AITaskType;
        inputTokens: number;
        outputTokens: number;
    }): CostRecord {
        const { MODEL_CONFIGS } = require("./types");
        const config = MODEL_CONFIGS[params.model];

        const estimatedCost =
            (params.inputTokens / 1000) * config.costPer1kInput +
            (params.outputTokens / 1000) * config.costPer1kOutput;

        const record: CostRecord = {
            id: `cost-${Date.now()}-${Math.random().toString(36).substring(7)}`,
            organizationId: params.organizationId,
            analysisId: params.analysisId,
            model: params.model,
            taskType: params.taskType,
            inputTokens: params.inputTokens,
            outputTokens: params.outputTokens,
            estimatedCost,
            timestamp: new Date(),
        };

        this.records.push(record);

        // Log for monitoring
        console.log(
            `[CostTracker] ${params.model} | ${params.taskType} | ` +
            `${params.inputTokens}in/${params.outputTokens}out | ` +
            `$${estimatedCost.toFixed(4)} | org:${params.organizationId}`
        );

        return record;
    }

    /**
     * Calculate token usage and cost from model response
     */
    calculateUsage(
        model: AIModel,
        inputTokens: number,
        outputTokens: number
    ): TokenUsage {
        const { MODEL_CONFIGS } = require("./types");
        const config = MODEL_CONFIGS[model];

        const estimatedCost =
            (inputTokens / 1000) * config.costPer1kInput +
            (outputTokens / 1000) * config.costPer1kOutput;

        return {
            inputTokens,
            outputTokens,
            totalTokens: inputTokens + outputTokens,
            estimatedCost,
        };
    }

    /**
     * Get cost summary for an organization within a date range
     */
    getCostSummary(
        organizationId: string,
        startDate?: Date,
        endDate?: Date
    ): CostSummary {
        const start = startDate || new Date(0);
        const end = endDate || new Date();

        const filtered = this.records.filter(
            (r) =>
                r.organizationId === organizationId &&
                r.timestamp >= start &&
                r.timestamp <= end
        );

        // Aggregate by model
        const byModel: Record<string, { cost: number; tokens: number }> = {};
        const byTaskType: Record<string, { cost: number; tokens: number }> = {};

        let totalCost = 0;
        let totalTokens = 0;

        for (const record of filtered) {
            totalCost += record.estimatedCost;
            totalTokens += record.inputTokens + record.outputTokens;

            // By model
            if (!byModel[record.model]) {
                byModel[record.model] = { cost: 0, tokens: 0 };
            }
            byModel[record.model].cost += record.estimatedCost;
            byModel[record.model].tokens +=
                record.inputTokens + record.outputTokens;

            // By task type
            if (!byTaskType[record.taskType]) {
                byTaskType[record.taskType] = { cost: 0, tokens: 0 };
            }
            byTaskType[record.taskType].cost += record.estimatedCost;
            byTaskType[record.taskType].tokens +=
                record.inputTokens + record.outputTokens;
        }

        return {
            organizationId,
            totalCost,
            totalTokens,
            byModel: byModel as any,
            byTaskType: byTaskType as any,
            period: { start, end },
        };
    }

    /**
     * Get records for an analysis
     */
    getRecordsForAnalysis(analysisId: string): CostRecord[] {
        return this.records.filter((r) => r.analysisId === analysisId);
    }

    /**
     * Get total cost for an analysis
     */
    getAnalysisCost(analysisId: string): number {
        return this.getRecordsForAnalysis(analysisId).reduce(
            (sum, r) => sum + r.estimatedCost,
            0
        );
    }

    /**
     * Clear all records (for testing)
     */
    clearRecords(): void {
        this.records.length = 0;
    }
}

// Export singleton instance
export const costTracker = new CostTracker();
