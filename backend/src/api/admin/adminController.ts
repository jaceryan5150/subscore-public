/**
 * Admin Controller
 * Administrative endpoints for system oversight and meta-learning
 */

import type { Request, Response } from "express";
import prisma from "../../db/client";

// ========================================
// Analytics & Metrics
// ========================================

/**
 * GET /api/admin/analytics
 * Comprehensive analytics dashboard data
 */
export async function getAnalytics(req: Request, res: Response) {
  try {
    const organizationId = req.user!.organizationId;

    // Time range filter (default: last 30 days)
    const days = parseInt(req.query.days as string) || 30;
    const startDate = new Date();
    startDate.setDate(startDate.getDate() - days);

    // Parallel queries for performance
    const [
      // Overall stats
      totalContracts,
      totalAnalyses,
      completedAnalyses,
      totalClauses,

      // Risk distribution
      riskDistribution,

      // Clause type distribution
      clauseTypeDistribution,

      // Recent activity (contracts per day)
      recentActivity,

      // Top rule hits
      topRuleHits,

      // Average analysis time
      avgAnalysisTime,
    ] = await Promise.all([
      // Basic counts (scoped to the caller's organization)
      prisma.contract.count({ where: { organizationId } }),
      prisma.analysis.count({ where: { contract: { organizationId } } }),
      prisma.analysis.count({ where: { status: "completed", contract: { organizationId } } }),
      prisma.clause.count({ where: { analysis: { contract: { organizationId } } } }),

      // Risk distribution across the org's clauses
      prisma.clause.groupBy({
        by: ["adjustedRiskLevel"],
        _count: { id: true },
        where: { adjustedRiskLevel: { not: null }, analysis: { contract: { organizationId } } },
      }),

      // Clause type distribution (org-scoped)
      prisma.clause.groupBy({
        by: ["clauseType"],
        _count: { id: true },
        where: { clauseType: { not: null }, analysis: { contract: { organizationId } } },
      }),

      // Daily contract uploads (last N days), org-scoped
      prisma.$queryRaw<Array<{ date: string; count: bigint }>>`
        SELECT DATE(created_at) as date, COUNT(*) as count
        FROM contracts
        WHERE created_at >= ${startDate}
          AND organization_id = ${organizationId}
        GROUP BY DATE(created_at)
        ORDER BY date DESC
        LIMIT ${days}
      `,

      // Top rule hits from the org's clauses (joined to contracts for org scope)
      prisma.$queryRaw<Array<{ rule: string; count: bigint }>>`
        SELECT unnest(c.rule_hits) as rule, COUNT(*) as count
        FROM clauses c
        JOIN analyses a ON c.analysis_id = a.id
        JOIN contracts ct ON a.contract_id = ct.id
        WHERE c.rule_hits IS NOT NULL AND array_length(c.rule_hits, 1) > 0
          AND ct.organization_id = ${organizationId}
        GROUP BY unnest(c.rule_hits)
        ORDER BY count DESC
        LIMIT 15
      `,

      // Average analysis completion time (org-scoped)
      prisma.$queryRaw<[{ avg_seconds: number }]>`
        SELECT AVG(EXTRACT(EPOCH FROM (a.completed_at - a.started_at))) as avg_seconds
        FROM analyses a
        JOIN contracts ct ON a.contract_id = ct.id
        WHERE a.status = 'completed'
          AND a.started_at IS NOT NULL
          AND a.completed_at IS NOT NULL
          AND a.completed_at > a.started_at
          AND ct.organization_id = ${organizationId}
      `,
    ]);

    // Process and format results
    const riskBreakdown = {
      high: 0,
      medium: 0,
      low: 0,
    };
    riskDistribution.forEach((r) => {
      if (r.adjustedRiskLevel && r.adjustedRiskLevel in riskBreakdown) {
        riskBreakdown[r.adjustedRiskLevel as keyof typeof riskBreakdown] = r._count.id;
      }
    });

    const clauseTypes: Record<string, number> = {};
    clauseTypeDistribution.forEach((c) => {
      if (c.clauseType) {
        clauseTypes[c.clauseType] = c._count.id;
      }
    });

    const ruleHits = topRuleHits.map((r) => ({
      rule: r.rule,
      count: Number(r.count),
    }));

    const dailyActivity = recentActivity.map((r) => ({
      date: r.date,
      count: Number(r.count),
    }));

    res.json({
      summary: {
        totalContracts,
        totalAnalyses,
        completedAnalyses,
        totalClauses,
        successRate: totalAnalyses > 0
          ? Math.round((completedAnalyses / totalAnalyses) * 100)
          : 0,
        avgAnalysisTimeSeconds: Math.round(avgAnalysisTime[0]?.avg_seconds || 0),
      },
      riskDistribution: riskBreakdown,
      clauseTypeDistribution: clauseTypes,
      // Note: confidenceMetrics removed - parameterConfidence field not in schema yet
      confidenceMetrics: {
        average: 0,
        min: 0,
        max: 0,
      },
      topRuleHits: ruleHits,
      dailyActivity,
      timeRange: { days, startDate: startDate.toISOString() },
    });
  } catch (error) {
    console.error("Error getting analytics:", error);
    res.status(500).json({ error: "Failed to get analytics" });
  }
}

/**
 * GET /api/admin/clauses
 * Browse all clauses with filtering for training/review
 */
export async function listAllClauses(req: Request, res: Response) {
  try {
    const limit = parseInt(req.query.limit as string) || 50;
    const offset = parseInt(req.query.offset as string) || 0;
    const clauseType = req.query.clauseType as string;
    const riskLevel = req.query.riskLevel as string;
    // Note: minConfidence/maxConfidence filters removed - parameterConfidence field not in schema yet
    const hasRuleHits = req.query.hasRuleHits === "true";
    const search = req.query.search as string;

    // Build where clause — scoped to the caller's organization (tenant isolation)
    const where: any = {
      analysis: { contract: { organizationId: req.user!.organizationId } },
    };

    if (clauseType) where.clauseType = clauseType;
    if (riskLevel) where.adjustedRiskLevel = riskLevel;
    // parameterConfidence filter not available - field not in schema
    if (hasRuleHits) {
      where.ruleHits = { isEmpty: false };
    }
    if (search) {
      where.OR = [
        { text: { contains: search, mode: "insensitive" } },
        { heading: { contains: search, mode: "insensitive" } },
      ];
    }

    const [clauses, total] = await Promise.all([
      prisma.clause.findMany({
        where,
        include: {
          analysis: {
            select: {
              id: true,
              contract: {
                select: {
                  id: true,
                  title: true,
                  gcName: true,
                },
              },
            },
          },
        },
        orderBy: { createdAt: "desc" },
        take: limit,
        skip: offset,
      }),
      prisma.clause.count({ where }),
    ]);

    res.json({
      clauses,
      total,
      limit,
      offset,
      filters: { clauseType, riskLevel, hasRuleHits, search },
    });
  } catch (error) {
    console.error("Error listing clauses:", error);
    res.status(500).json({ error: "Failed to list clauses" });
  }
}

/**
 * GET /api/admin/clauses/:id
 * Get single clause with full details for review/training
 */
export async function getClauseDetail(req: Request, res: Response) {
  try {
    const { id } = req.params;

    const clause = await prisma.clause.findFirst({
      where: {
        id,
        analysis: { contract: { organizationId: req.user!.organizationId } },
      },
      include: {
        analysis: {
          include: {
            contract: {
              select: {
                id: true,
                title: true,
                gcName: true,
                projectName: true,
              },
            },
          },
        },
        feedback: {
          include: {
            user: {
              select: {
                id: true,
                email: true,
                firstName: true,
                lastName: true,
              },
            },
          },
          orderBy: { createdAt: "desc" },
        },
      },
    });

    if (!clause) {
      return res.status(404).json({ error: "Clause not found" });
    }

    res.json({ clause });
  } catch (error) {
    console.error("Error getting clause detail:", error);
    res.status(500).json({ error: "Failed to get clause detail" });
  }
}

/**
 * POST /api/admin/clauses/:id/feedback
 * Add admin feedback to a clause (for training)
 */
export async function addClauseFeedback(req: Request, res: Response) {
  try {
    const { id } = req.params;
    const userId = req.user!.userId;
    const {
      overrideRiskLevel,
      overrideRiskScore,
      overrideText,
      comments,
      labels,
      isGoldStandard,
    } = req.body;

    // Verify clause exists AND belongs to the caller's organization (tenant isolation)
    const clause = await prisma.clause.findFirst({
      where: {
        id,
        analysis: { contract: { organizationId: req.user!.organizationId } },
      },
      select: { analysisId: true },
    });

    if (!clause) {
      return res.status(404).json({ error: "Clause not found" });
    }

    // Create feedback
    const feedback = await prisma.clauseFeedback.create({
      data: {
        analysisId: clause.analysisId,
        clauseId: id,
        userId,
        overrideRiskLevel,
        overrideRiskScore,
        overrideText,
        comments,
        labels: labels || [],
      },
    });

    // If marked as gold standard, update clause tags
    if (isGoldStandard) {
      await prisma.clause.update({
        where: { id },
        data: {
          tags: {
            push: "gold_standard",
          },
        },
      });
    }

    res.status(201).json({ feedback });
  } catch (error) {
    console.error("Error adding clause feedback:", error);
    res.status(500).json({ error: "Failed to add feedback" });
  }
}

/**
 * GET /api/admin/feedback
 * List all feedback for review
 */
export async function listFeedback(req: Request, res: Response) {
  try {
    const limit = parseInt(req.query.limit as string) || 50;
    const offset = parseInt(req.query.offset as string) || 0;
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    const _status = req.query.status as string; // 'pending', 'reviewed', 'applied' - TODO: implement filtering

    // Scope feedback to the caller's organization (via analysis → contract)
    const where = {
      analysis: { contract: { organizationId: req.user!.organizationId } },
    };

    const feedback = await prisma.clauseFeedback.findMany({
      where,
      include: {
        clause: {
          select: {
            id: true,
            text: true,
            clauseType: true,
            adjustedRiskLevel: true,
            adjustedRiskScore: true,
          },
        },
        user: {
          select: {
            id: true,
            email: true,
            firstName: true,
            lastName: true,
          },
        },
      },
      orderBy: { createdAt: "desc" },
      take: limit,
      skip: offset,
    });

    const total = await prisma.clauseFeedback.count({ where });

    res.json({
      feedback,
      total,
      limit,
      offset,
    });
  } catch (error) {
    console.error("Error listing feedback:", error);
    res.status(500).json({ error: "Failed to list feedback" });
  }
}

// ========================================
// Training Examples Management
// ========================================

/**
 * GET /api/admin/training-examples
 * List training examples (gold standard clauses)
 */
export async function listTrainingExamples(req: Request, res: Response) {
  try {
    const limit = parseInt(req.query.limit as string) || 50;
    const offset = parseInt(req.query.offset as string) || 0;
    const clauseType = req.query.clauseType as string;

    // Get clauses marked as gold_standard
    const where: any = {
      tags: { has: "gold_standard" },
      analysis: { contract: { organizationId: req.user!.organizationId } },
    };

    if (clauseType) {
      where.clauseType = clauseType;
    }

    const [clauses, total] = await Promise.all([
      prisma.clause.findMany({
        where,
        include: {
          feedback: {
            orderBy: { createdAt: "desc" },
            take: 1,
          },
        },
        orderBy: { createdAt: "desc" },
        take: limit,
        skip: offset,
      }),
      prisma.clause.count({ where }),
    ]);

    res.json({
      trainingExamples: clauses,
      total,
      limit,
      offset,
    });
  } catch (error) {
    console.error("Error listing training examples:", error);
    res.status(500).json({ error: "Failed to list training examples" });
  }
}

/**
 * POST /api/admin/training-examples
 * Add a new training example (manual entry)
 */
export async function addTrainingExample(req: Request, res: Response) {
  try {
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    const {
      clauseText: _clauseText,
      expectedClauseType: _expectedClauseType,
      expectedRiskLevel: _expectedRiskLevel,
      expectedRiskScore: _expectedRiskScore,
      expectedParameters: _expectedParameters,
      notes: _notes,
    } = req.body;

    // For manual training examples, we need to create a synthetic clause
    // This is stored in a separate structure for learning purposes
    // For now, we'll store in the feedback system with a special marker

    // Create a placeholder analysis and clause for training
    // In production, you might want a dedicated training_examples table

    res.status(501).json({
      error: "Not implemented",
      message: "Manual training example entry will be implemented in Phase 2. For now, mark existing clauses as gold_standard via the feedback endpoint."
    });
  } catch (error) {
    console.error("Error adding training example:", error);
    res.status(500).json({ error: "Failed to add training example" });
  }
}

// ========================================
// Original Endpoints (Enhanced)
// ========================================

/**
 * GET /api/admin/analyses
 * List analyses for the caller's organization (admin only)
 */
export async function listAllAnalyses(req: Request, res: Response) {
  try {
    const limit = parseInt(req.query.limit as string) || 50;
    const offset = parseInt(req.query.offset as string) || 0;
    const status = req.query.status as string;

    const where: any = {
      contract: { organizationId: req.user!.organizationId },
    };
    if (status) {
      where.status = status;
    }

    const [analyses, total] = await Promise.all([
      prisma.analysis.findMany({
        where,
        include: {
          contract: {
            select: {
              id: true,
              title: true,
              organization: {
                select: {
                  id: true,
                  name: true,
                },
              },
            },
          },
        },
        orderBy: { createdAt: "desc" },
        take: limit,
        skip: offset,
      }),
      prisma.analysis.count({ where }),
    ]);

    res.json({
      analyses,
      total,
      limit,
      offset,
    });
  } catch (error) {
    console.error("Error listing all analyses:", error);
    res.status(500).json({ error: "Failed to list analyses" });
  }
}

/**
 * GET /api/admin/stats
 * System statistics for the caller's organization (admin only)
 */
export async function getSystemStats(req: Request, res: Response) {
  try {
    const organizationId = req.user!.organizationId;

    const [
      totalOrgs,
      totalUsers,
      totalContracts,
      totalAnalyses,
      completedAnalyses,
      failedAnalyses,
      inProgressAnalyses,
    ] = await Promise.all([
      prisma.organization.count({ where: { id: organizationId } }),
      prisma.user.count({ where: { organizationId } }),
      prisma.contract.count({ where: { organizationId } }),
      prisma.analysis.count({ where: { contract: { organizationId } } }),
      prisma.analysis.count({ where: { status: "completed", contract: { organizationId } } }),
      prisma.analysis.count({ where: { status: "failed", contract: { organizationId } } }),
      prisma.analysis.count({ where: { status: "in_progress", contract: { organizationId } } }),
    ]);

    // Average analysis time for the org's completed analyses
    const avgAnalysisTime = await prisma.$queryRaw<[{ avg: number }]>`
      SELECT AVG(EXTRACT(EPOCH FROM (a.completed_at - a.started_at))) as avg
      FROM analyses a
      JOIN contracts ct ON a.contract_id = ct.id
      WHERE a.status = 'completed'
        AND a.started_at IS NOT NULL
        AND a.completed_at IS NOT NULL
        AND ct.organization_id = ${organizationId}
    `;

    const avgTimeSeconds = avgAnalysisTime[0]?.avg || 0;

    res.json({
      organizations: {
        total: totalOrgs,
      },
      users: {
        total: totalUsers,
      },
      contracts: {
        total: totalContracts,
      },
      analyses: {
        total: totalAnalyses,
        completed: completedAnalyses,
        failed: failedAnalyses,
        inProgress: inProgressAnalyses,
        avgCompletionTimeSeconds: Math.round(avgTimeSeconds),
      },
    });
  } catch (error) {
    console.error("Error getting system stats:", error);
    res.status(500).json({ error: "Failed to get system stats" });
  }
}

/**
 * GET /api/admin/rulesets
 * List all rulesets (admin only)
 */
export async function listRulesets(req: Request, res: Response) {
  try {
    const rulesets = await prisma.ruleset.findMany({
      orderBy: { version: "desc" },
    });

    res.json({
      rulesets,
      total: rulesets.length,
    });
  } catch (error) {
    console.error("Error listing rulesets:", error);
    res.status(500).json({ error: "Failed to list rulesets" });
  }
}

/**
 * GET /api/admin/recent-errors
 * Get recent failed analyses (admin only)
 */
export async function getRecentErrors(req: Request, res: Response) {
  try {
    const limit = parseInt(req.query.limit as string) || 20;

    const failedAnalyses = await prisma.analysis.findMany({
      where: {
        status: "failed",
        contract: { organizationId: req.user!.organizationId },
      },
      include: {
        contract: {
          select: {
            id: true,
            title: true,
            organization: {
              select: {
                id: true,
                name: true,
              },
            },
          },
        },
      },
      orderBy: { updatedAt: "desc" },
      take: limit,
    });

    res.json({
      errors: failedAnalyses,
      total: failedAnalyses.length,
    });
  } catch (error) {
    console.error("Error getting recent errors:", error);
    res.status(500).json({ error: "Failed to get recent errors" });
  }
}
