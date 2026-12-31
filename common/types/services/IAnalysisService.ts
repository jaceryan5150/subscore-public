/**
 * Analysis Service Interface
 * Defines the contract for contract analysis operations
 */

import type { Analysis, Clause, RiskLevel } from "../domain";

export interface AnalysisProgress {
    phase: string;
    percentage: number;
    message?: string;
}

export interface JobStatus {
    jobId: string;
    state: "waiting" | "active" | "completed" | "failed";
    progress?: AnalysisProgress;
    error?: string;
    result?: {
        analysisId: string;
    };
}

export interface AnalysisResult {
    analysis: Analysis;
    clauses: Clause[];
    summary: {
        totalClauses: number;
        highRiskCount: number;
        mediumRiskCount: number;
        lowRiskCount: number;
        overallRiskScore: number;
        overallRiskLevel: RiskLevel;
    };
}

export interface IAnalysisService {
    /**
     * Start analysis on a contract (queues background job)
     */
    startAnalysis(
        contractId: string,
        organizationId: string
    ): Promise<{ jobId: string }>;

    /**
     * Get status of an analysis job
     */
    getJobStatus(jobId: string): Promise<JobStatus>;

    /**
     * Cancel a running analysis job
     */
    cancelJob(jobId: string): Promise<void>;

    /**
     * Retry a failed analysis job
     */
    retryJob(jobId: string): Promise<{ jobId: string }>;

    /**
     * Get completed analysis results
     */
    getResults(
        analysisId: string,
        organizationId: string
    ): Promise<AnalysisResult | null>;

    /**
     * List analyses for a contract
     */
    listByContract(
        contractId: string,
        organizationId: string
    ): Promise<Analysis[]>;

    /**
     * Get clauses for an analysis with pagination
     */
    getClauses(
        analysisId: string,
        organizationId: string,
        options?: {
            page?: number;
            limit?: number;
            riskLevel?: RiskLevel;
            clauseType?: string;
        }
    ): Promise<{
        clauses: Clause[];
        total: number;
        page: number;
        limit: number;
    }>;
}
