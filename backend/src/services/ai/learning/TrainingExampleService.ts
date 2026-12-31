/**
 * Training Example Service
 * Curates training examples from user feedback for fine-tuning
 */

import type { PrismaClient, Prisma } from "@prisma/client";

// ========================================
// Types
// ========================================

export interface TrainingExampleInput {
    taskType: "classification" | "risk_assessment" | "negotiation" | "summarization";
    inputText: string;
    clauseType?: string;
    contextData?: Record<string, unknown>;
    aiOutput: Record<string, unknown>;
    goldOutput: Record<string, unknown>;
    sourceType: "user_override" | "explicit_feedback" | "expert_annotation" | "synthetic";
    sourceClauseId?: string;
    sourceUserId?: string;
    sourceOrgId?: string;
    tags?: string[];
    notes?: string;
}

export interface ExampleStats {
    total: number;
    byTaskType: Record<string, number>;
    byQuality: Record<string, number>;
    bySource: Record<string, number>;
}

// ========================================
// Training Example Service
// ========================================

export class TrainingExampleService {
    private prisma: PrismaClient;

    constructor(prisma: PrismaClient) {
        this.prisma = prisma;
    }

    /**
     * Create a training example from feedback
     */
    async createFromFeedback(input: TrainingExampleInput): Promise<string> {
        const example = await this.prisma.trainingExample.create({
            data: {
                taskType: input.taskType,
                inputText: input.inputText,
                clauseType: input.clauseType,
                contextData: input.contextData as Prisma.InputJsonValue,
                aiOutput: input.aiOutput as Prisma.InputJsonValue,
                goldOutput: input.goldOutput as Prisma.InputJsonValue,
                sourceType: input.sourceType,
                sourceClauseId: input.sourceClauseId,
                sourceUserId: input.sourceUserId,
                sourceOrgId: input.sourceOrgId,
                tags: input.tags || [],
                notes: input.notes,
                quality: "unreviewed",
            },
        });

        console.log(`[TrainingExample] Created example ${example.id} for ${input.taskType}`);
        return example.id;
    }

    /**
     * Create training example from a human override
     */
    async createFromOverride(
        clauseId: string,
        taskType: "classification" | "risk_assessment",
        aiOutput: Record<string, unknown>,
        humanCorrection: Record<string, unknown>,
        userId: string,
        orgId: string
    ): Promise<string> {
        // Get clause text
        const clause = await this.prisma.clause.findUnique({
            where: { id: clauseId },
            select: { text: true, clauseType: true },
        });

        if (!clause) {
            throw new Error(`Clause not found: ${clauseId}`);
        }

        return this.createFromFeedback({
            taskType,
            inputText: clause.text,
            clauseType: clause.clauseType || undefined,
            aiOutput,
            goldOutput: humanCorrection,
            sourceType: "user_override",
            sourceClauseId: clauseId,
            sourceUserId: userId,
            sourceOrgId: orgId,
        });
    }

    /**
     * Review and approve/reject an example
     */
    async reviewExample(
        exampleId: string,
        decision: "approved" | "rejected" | "needs_review",
        reviewerId: string,
        notes?: string
    ): Promise<void> {
        await this.prisma.trainingExample.update({
            where: { id: exampleId },
            data: {
                quality: decision,
                reviewedAt: new Date(),
                reviewedBy: reviewerId,
                notes: notes || undefined,
                expertReviewed: true,
            },
        });

        console.log(`[TrainingExample] ${exampleId} marked as ${decision}`);
    }

    /**
     * Get examples for training export
     */
    async getApprovedExamples(
        taskType?: string,
        clauseType?: string,
        limit?: number
    ) {
        return this.prisma.trainingExample.findMany({
            where: {
                quality: "approved",
                taskType: taskType || undefined,
                clauseType: clauseType || undefined,
            },
            orderBy: { createdAt: "desc" },
            take: limit || 1000,
        });
    }

    /**
     * Get examples for few-shot prompting
     */
    async getFewShotExamples(
        taskType: string,
        clauseType?: string,
        count: number = 3
    ) {
        const examples = await this.prisma.trainingExample.findMany({
            where: {
                quality: "approved",
                taskType,
                clauseType: clauseType || undefined,
                confidenceScore: { gte: 0.8 },
            },
            orderBy: { usedAsFewShot: "asc" }, // Prefer less-used examples for diversity
            take: count,
        });

        // Increment usage counter
        if (examples.length > 0) {
            await this.prisma.trainingExample.updateMany({
                where: { id: { in: examples.map(e => e.id) } },
                data: { usedAsFewShot: { increment: 1 } },
            });
        }

        return examples;
    }

    /**
     * Get pending examples for review
     */
    async getPendingReview(limit: number = 50) {
        return this.prisma.trainingExample.findMany({
            where: { quality: "unreviewed" },
            orderBy: { createdAt: "asc" },
            take: limit,
        });
    }

    /**
     * Get statistics about training examples
     */
    async getStats(): Promise<ExampleStats> {
        const [total, byTaskType, byQuality, bySource] = await Promise.all([
            this.prisma.trainingExample.count(),
            this.prisma.trainingExample.groupBy({
                by: ["taskType"],
                _count: true,
            }),
            this.prisma.trainingExample.groupBy({
                by: ["quality"],
                _count: true,
            }),
            this.prisma.trainingExample.groupBy({
                by: ["sourceType"],
                _count: true,
            }),
        ]);

        return {
            total,
            byTaskType: Object.fromEntries(byTaskType.map(r => [r.taskType, r._count])),
            byQuality: Object.fromEntries(byQuality.map(r => [r.quality, r._count])),
            bySource: Object.fromEntries(bySource.map(r => [r.sourceType, r._count])),
        };
    }

    /**
     * Export examples for fine-tuning (OpenAI format)
     */
    async exportForFineTuning(taskType: string): Promise<string> {
        const examples = await this.getApprovedExamples(taskType);

        const jsonlLines = examples.map(ex => {
            // Format for OpenAI fine-tuning
            return JSON.stringify({
                messages: [
                    { role: "system", content: `You are an expert ${taskType} AI.` },
                    { role: "user", content: ex.inputText },
                    { role: "assistant", content: JSON.stringify(ex.goldOutput) },
                ],
            });
        });

        return jsonlLines.join("\n");
    }
}

// Factory function
export function createTrainingExampleService(prisma: PrismaClient): TrainingExampleService {
    return new TrainingExampleService(prisma);
}
