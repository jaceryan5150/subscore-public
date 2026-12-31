/**
 * Analysis Repository
 * Data access layer for analyses and clauses
 * No business logic - pure CRUD operations
 */

import type { Analysis, Clause } from "@subscore/common";
import prisma from "../client";

export interface CreateAnalysisData {
  contractId: string;
  llmModel?: string;
  promptVersion?: string;
  rulesetVersion?: string;
}

export interface UpdateAnalysisData {
  status?: string;
  overallRiskScore?: number;
  overallRiskLevel?: string;
  mainThemes?: string[];
  summaryText?: string;
  escalationLevel?: string;
  negotiationNotes?: string;
  startedAt?: Date;
  completedAt?: Date;
}

export interface CreateClauseData {
  analysisId: string;
  index: number;
  heading?: string;
  text: string;
  pageStart?: number;
  pageEnd?: number;
  sectionId?: string;
}

export interface UpdateClauseData {
  clauseType?: string;
  subType?: string;
  llmRiskLevel?: string;
  llmRiskScore?: number;
  llmExplanation?: string;
  ruleHits?: string[];
  tags?: string[];
  adjustedRiskScore?: number;
  adjustedRiskLevel?: string;
  suggestedRevision?: string;
  negotiationPoints?: string;
  // NEW: Two-tier surgical edits
  safeEditText?: string | null;
  safeEditRationale?: string | null;
  safeEditConfidence?: number | null;
  stretchEditText?: string | null;
  stretchEditRationale?: string | null;
  stretchEditConfidence?: number | null;
  changedPhrases?: string[];
  editStrategy?: string | null;
  qaFlags?: string[];
}

export class AnalysisRepository {
  /**
   * Create a new analysis
   */
  async create(data: CreateAnalysisData): Promise<Analysis> {
    const analysis = await prisma.analysis.create({
      data: {
        ...data,
        status: "not_started",
        mainThemes: [],
      },
    });

    return this.mapToAnalysis(analysis);
  }

  /**
   * Find analysis by ID
   */
  async findById(id: string): Promise<Analysis | null> {
    const analysis = await prisma.analysis.findUnique({
      where: { id },
    });

    return analysis ? this.mapToAnalysis(analysis) : null;
  }

  /**
   * Find latest analysis for a contract
   */
  async findLatestForContract(contractId: string): Promise<Analysis | null> {
    const analysis = await prisma.analysis.findFirst({
      where: { contractId },
      orderBy: { createdAt: "desc" },
    });

    return analysis ? this.mapToAnalysis(analysis) : null;
  }

  /**
   * List all analyses for a contract
   */
  async listByContractId(
    contractId: string,
    options?: { limit?: number; offset?: number }
  ): Promise<{
    analyses: Analysis[];
    total: number;
  }> {
    const { limit = 100, offset = 0 } = options || {};
    const where = { contractId };

    const [analyses, total] = await Promise.all([
      prisma.analysis.findMany({
        where,
        orderBy: { createdAt: "desc" },
        take: limit,
        skip: offset,
      }),
      prisma.analysis.count({ where }),
    ]);

    return {
      analyses: analyses.map((a) => this.mapToAnalysis(a)),
      total,
    };
  }

  /**
   * Update analysis
   */
  async update(id: string, data: UpdateAnalysisData): Promise<Analysis> {
    const analysis = await prisma.analysis.update({
      where: { id },
      data,
    });

    return this.mapToAnalysis(analysis);
  }

  /**
   * Update analysis status
   */
  async updateStatus(id: string, status: string): Promise<Analysis> {
    const data: UpdateAnalysisData = { status };

    if (status === "in_progress" && !data.startedAt) {
      data.startedAt = new Date();
    }

    if (status === "completed" && !data.completedAt) {
      data.completedAt = new Date();
    }

    return this.update(id, data);
  }

  // ========================================
  // Clause Operations
  // ========================================

  /**
   * Create a new clause
   */
  async createClause(data: CreateClauseData): Promise<Clause> {
    const clause = await prisma.clause.create({
      data: {
        ...data,
        ruleHits: [],
        tags: [],
        qaFlags: [],
      },
    });

    return this.mapToClause(clause);
  }

  /**
   * Bulk create clauses
   */
  async createManyClause(clauses: CreateClauseData[]): Promise<number> {
    const result = await prisma.clause.createMany({
      data: clauses.map((c) => ({
        ...c,
        ruleHits: [],
        tags: [],
        qaFlags: [],
      })),
    });

    return result.count;
  }

  /**
   * Find clause by ID
   */
  async findClauseById(id: string): Promise<Clause | null> {
    const clause = await prisma.clause.findUnique({
      where: { id },
    });

    return clause ? this.mapToClause(clause) : null;
  }

  /**
   * List clauses for an analysis
   */
  async listClauses(
    analysisId: string,
    options?: { limit?: number; offset?: number }
  ): Promise<{
    clauses: Clause[];
    total: number;
  }> {
    const { limit = 100, offset = 0 } = options || {};

    const where = { analysisId };

    const [clauses, total] = await Promise.all([
      prisma.clause.findMany({
        where,
        orderBy: { index: "asc" },
        take: limit,
        skip: offset,
      }),
      prisma.clause.count({ where }),
    ]);

    return {
      clauses: clauses.map((c) => this.mapToClause(c)),
      total,
    };
  }

  /**
   * List clauses with filters
   */
  async listClausesWithFilters(
    analysisId: string,
    filters?: {
      riskLevel?: string;
      clauseType?: string;
      limit?: number;
      offset?: number;
      sortBy?: "index" | "risk" | "type";
      sortOrder?: "asc" | "desc";
    }
  ): Promise<{
    clauses: Clause[];
    total: number;
  }> {
    const {
      riskLevel,
      clauseType,
      limit = 100,
      offset = 0,
      sortBy = "index",
      sortOrder = "asc",
    } = filters || {};

    // Build where clause
    const where: any = { analysisId };

    if (riskLevel) {
      where.adjustedRiskLevel = riskLevel;
    }

    if (clauseType) {
      where.clauseType = clauseType;
    }

    // Build orderBy clause
    let orderBy: any = { index: sortOrder };

    if (sortBy === "risk") {
      orderBy = { adjustedRiskScore: sortOrder };
    } else if (sortBy === "type") {
      orderBy = { clauseType: sortOrder };
    }

    const [clauses, total] = await Promise.all([
      prisma.clause.findMany({
        where,
        orderBy,
        take: limit,
        skip: offset,
      }),
      prisma.clause.count({ where }),
    ]);

    return {
      clauses: clauses.map((c) => this.mapToClause(c)),
      total,
    };
  }

  /**
   * Update clause
   */
  async updateClause(id: string, data: UpdateClauseData): Promise<Clause> {
    const clause = await prisma.clause.update({
      where: { id },
      data,
    });

    return this.mapToClause(clause);
  }

  /**
   * Bulk update clauses
   */
  async updateManyClauses(
    updates: Array<{ id: string; data: UpdateClauseData }>
  ): Promise<void> {
    await prisma.$transaction(
      updates.map((update) =>
        prisma.clause.update({
          where: { id: update.id },
          data: update.data,
        })
      )
    );
  }

  // ========================================
  // Mappers
  // ========================================

  private mapToAnalysis(prismaAnalysis: any): Analysis {
    return {
      id: prismaAnalysis.id,
      contractId: prismaAnalysis.contractId,
      status: prismaAnalysis.status,
      overallRiskScore: prismaAnalysis.overallRiskScore,
      overallRiskLevel: prismaAnalysis.overallRiskLevel,
      mainThemes: prismaAnalysis.mainThemes || [],
      summaryText: prismaAnalysis.summaryText,
      llmModel: prismaAnalysis.llmModel,
      promptVersion: prismaAnalysis.promptVersion,
      rulesetVersion: prismaAnalysis.rulesetVersion,
      startedAt: prismaAnalysis.startedAt?.toISOString(),
      completedAt: prismaAnalysis.completedAt?.toISOString(),
      createdAt: prismaAnalysis.createdAt.toISOString(),
      updatedAt: prismaAnalysis.updatedAt.toISOString(),
    };
  }

  private mapToClause(prismaClause: any): Clause {
    return {
      id: prismaClause.id,
      analysisId: prismaClause.analysisId,
      index: prismaClause.index,
      heading: prismaClause.heading,
      text: prismaClause.text,
      pageStart: prismaClause.pageStart,
      pageEnd: prismaClause.pageEnd,
      clauseType: prismaClause.clauseType,
      subType: prismaClause.subType,
      llmRiskLevel: prismaClause.llmRiskLevel,
      llmRiskScore: prismaClause.llmRiskScore,
      llmExplanation: prismaClause.llmExplanation,
      ruleHits: prismaClause.ruleHits || [],
      tags: prismaClause.tags || [],
      adjustedRiskScore: prismaClause.adjustedRiskScore,
      adjustedRiskLevel: prismaClause.adjustedRiskLevel,
      suggestedRevision: prismaClause.suggestedRevision,
      negotiationTalkingPoints: prismaClause.negotiationPoints,
      // NEW: Two-tier surgical edits
      safeEditText: prismaClause.safeEditText,
      safeEditRationale: prismaClause.safeEditRationale,
      safeEditConfidence: prismaClause.safeEditConfidence,
      stretchEditText: prismaClause.stretchEditText,
      stretchEditRationale: prismaClause.stretchEditRationale,
      stretchEditConfidence: prismaClause.stretchEditConfidence,
      changedPhrases: prismaClause.changedPhrases || [],
      editStrategy: prismaClause.editStrategy,
      qaFlags: prismaClause.qaFlags || [],
      createdAt: prismaClause.createdAt.toISOString(),
      updatedAt: prismaClause.updatedAt.toISOString(),
    };
  }
}

// Export singleton instance
export const analysisRepository = new AnalysisRepository();
