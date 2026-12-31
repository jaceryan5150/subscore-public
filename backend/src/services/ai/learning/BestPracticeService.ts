/**
 * Best Practice Service
 * Manages industry best practices for clause language and negotiation patterns
 * 
 * Purpose:
 * - Stores proven clause patterns with acceptance rates
 * - Provides few-shot examples for prompts
 * - Updates success rates based on user feedback
 */

import type { PrismaClient, Prisma } from "@prisma/client";

// ========================================
// Types
// ========================================

export interface BestPractice {
    id: string;
    clauseType: string;
    pattern: string;
    successCount: number;
    failureCount: number;
    acceptanceRate: number;
    exampleText: string;
    counterLanguage?: string;
    industry?: string;
    source: "system" | "learned";
    isActive: boolean;
}

export interface BestPracticeMatch {
    practice: BestPractice;
    similarity: number;
}

// ========================================
// Best Practice Service
// ========================================

export class BestPracticeService {
    private prisma: PrismaClient;

    constructor(prisma: PrismaClient) {
        this.prisma = prisma;
    }

    /**
     * Find best practices for a clause type
     */
    async findByClauseType(
        clauseType: string,
        limit: number = 5
    ): Promise<BestPractice[]> {
        const practices = await this.prisma.industryBestPractice.findMany({
            where: {
                clauseType,
                isActive: true,
            },
            orderBy: { successCount: "desc" },
            take: limit,
        });

        return practices.map(p => ({
            id: p.id,
            clauseType: p.clauseType,
            pattern: p.pattern,
            successCount: p.successCount,
            failureCount: p.failureCount,
            acceptanceRate: this.calculateAcceptanceRate(p.successCount, p.failureCount),
            exampleText: p.exampleText,
            counterLanguage: p.counterLanguage || undefined,
            industry: p.industry || undefined,
            source: p.source as "system" | "learned",
            isActive: p.isActive,
        }));
    }

    /**
     * Get counter-language suggestions for a clause
     */
    async getCounterLanguage(
        clauseType: string,
        riskLevel: string
    ): Promise<string[]> {
        const practices = await this.prisma.industryBestPractice.findMany({
            where: {
                clauseType,
                isActive: true,
                counterLanguage: { not: null },
            },
            orderBy: { successCount: "desc" },
            take: 3,
        });

        return practices
            .filter(p => p.counterLanguage)
            .map(p => p.counterLanguage as string);
    }

    /**
     * Get few-shot examples for prompts
     */
    async getFewShotExamples(
        clauseType: string,
        count: number = 2
    ): Promise<{ input: string; output: string }[]> {
        const practices = await this.prisma.industryBestPractice.findMany({
            where: {
                clauseType,
                isActive: true,
                successCount: { gte: 5 }, // Only use proven patterns
            },
            orderBy: { successCount: "desc" },
            take: count,
        });

        return practices.map(p => ({
            input: p.exampleText,
            output: p.counterLanguage || p.exampleText,
        }));
    }

    /**
     * Record a success (user accepted the pattern)
     */
    async recordSuccess(practiceId: string): Promise<void> {
        await this.prisma.industryBestPractice.update({
            where: { id: practiceId },
            data: {
                successCount: { increment: 1 },
                lastUsedAt: new Date(),
            },
        });

        console.log(`[BestPractice] Success recorded for ${practiceId}`);
    }

    /**
     * Record a failure (user rejected the pattern)
     */
    async recordFailure(practiceId: string): Promise<void> {
        await this.prisma.industryBestPractice.update({
            where: { id: practiceId },
            data: {
                failureCount: { increment: 1 },
                lastUsedAt: new Date(),
            },
        });

        // Deactivate if acceptance rate drops too low
        const practice = await this.prisma.industryBestPractice.findUnique({
            where: { id: practiceId },
        });

        if (practice) {
            const total = practice.successCount + practice.failureCount;
            const rate = this.calculateAcceptanceRate(practice.successCount, practice.failureCount);

            if (total >= 10 && rate < 30) {
                await this.prisma.industryBestPractice.update({
                    where: { id: practiceId },
                    data: { isActive: false },
                });
                console.log(`[BestPractice] Deactivated ${practiceId} due to low acceptance rate (${rate}%)`);
            }
        }
    }

    /**
     * Create a new best practice from learned pattern
     */
    async createFromLearning(input: {
        clauseType: string;
        pattern: string;
        exampleText: string;
        counterLanguage?: string;
        industry?: string;
    }): Promise<string> {
        const practice = await this.prisma.industryBestPractice.create({
            data: {
                clauseType: input.clauseType,
                pattern: input.pattern,
                exampleText: input.exampleText,
                counterLanguage: input.counterLanguage,
                industry: input.industry,
                source: "learned",
                successCount: 1,
                failureCount: 0,
                isActive: true,
            },
        });

        console.log(`[BestPractice] Created learned practice ${practice.id} for ${input.clauseType}`);
        return practice.id;
    }

    /**
     * Get statistics about best practices
     */
    async getStats(): Promise<{
        total: number;
        active: number;
        byClauseType: Record<string, number>;
        avgAcceptanceRate: number;
    }> {
        const [total, active, byType] = await Promise.all([
            this.prisma.industryBestPractice.count(),
            this.prisma.industryBestPractice.count({ where: { isActive: true } }),
            this.prisma.industryBestPractice.groupBy({
                by: ["clauseType"],
                _count: true,
            }),
        ]);

        // Calculate average acceptance rate
        const allPractices = await this.prisma.industryBestPractice.findMany({
            where: { isActive: true },
            select: { successCount: true, failureCount: true },
        });

        const rates = allPractices.map(p =>
            this.calculateAcceptanceRate(p.successCount, p.failureCount)
        );
        const avgRate = rates.length > 0
            ? Math.round(rates.reduce((a, b) => a + b, 0) / rates.length)
            : 0;

        return {
            total,
            active,
            byClauseType: Object.fromEntries(byType.map(r => [r.clauseType, r._count])),
            avgAcceptanceRate: avgRate,
        };
    }

    private calculateAcceptanceRate(success: number, failure: number): number {
        const total = success + failure;
        return total > 0 ? Math.round((success / total) * 100) : 0;
    }
}

// Factory function
export function createBestPracticeService(prisma: PrismaClient): BestPracticeService {
    return new BestPracticeService(prisma);
}
