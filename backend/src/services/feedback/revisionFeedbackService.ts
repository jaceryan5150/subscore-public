/**
 * Revision Feedback Service
 * Handles feedback collection and learning from user interactions with surgical edits
 * 
 * WIRED TO LEARNING SYSTEM (2026-01-16):
 * - TrainingExampleService: Creates training examples from modified feedback
 * - EventService: Records all feedback events for audit trail
 */

import prisma from "../../db/client";
import { createTrainingExampleService, type TrainingExampleService } from "../ai/learning/TrainingExampleService";
import { getEventService, type EventService } from "../ai/learning/EventService";

export type RevisionTier = "safe" | "stretch" | "custom" | "none";
export type FeedbackAction = "accepted" | "rejected" | "modified" | "dismissed";

export interface RevisionFeedback {
  revisionTier: RevisionTier;
  action: FeedbackAction;
  modifiedText?: string;
  userComment?: string;
}

export interface FeedbackStats {
  totalFeedback: number;
  acceptanceByTier: {
    safe: { total: number; accepted: number; acceptanceRate: number };
    stretch: { total: number; accepted: number; acceptanceRate: number };
  };
  topAcceptedPatterns: Array<{
    clauseType: string;
    editStrategy: string;
    acceptanceRate: number;
  }>;
}

export class RevisionFeedbackService {
  private trainingExampleService: TrainingExampleService;
  private eventService: EventService;

  constructor() {
    this.trainingExampleService = createTrainingExampleService(prisma);
    this.eventService = getEventService(prisma);
  }

  /**
   * Record user feedback on a surgical edit
   */
  async recordFeedback(
    clauseId: string,
    userId: string,
    organizationId: string,
    feedback: RevisionFeedback
  ): Promise<void> {
    // Fetch clause to get context — scoped to the caller's org via the
    // clause -> analysis -> contract -> organization relation so feedback cannot be
    // written against another tenant's clause. A clause in another org resolves to
    // null here and surfaces as the same "not found" as a missing clause (no oracle).
    const clause = await prisma.clause.findFirst({
      where: { id: clauseId, analysis: { contract: { organizationId } } },
      select: {
        id: true,
        analysisId: true,
        text: true,
        clauseType: true,
        subType: true,
        adjustedRiskScore: true,
        ruleHits: true,
        safeEditText: true,
        stretchEditText: true,
      },
    });

    if (!clause) {
      throw new Error(`Clause ${clauseId} not found`);
    }

    // Create feedback record with snapshots for learning
    await prisma.clauseRevisionFeedback.create({
      data: {
        clauseId,
        userId,
        analysisId: clause.analysisId,
        revisionTier: feedback.revisionTier,
        action: feedback.action,
        modifiedText: feedback.modifiedText,
        userComment: feedback.userComment,
        // Snapshots of what was suggested
        suggestedSafe: clause.safeEditText,
        suggestedStretch: clause.stretchEditText,
        originalText: clause.text,
        // Context for learning
        clauseType: clause.clauseType,
        subType: clause.subType,
        riskScore: clause.adjustedRiskScore,
        ruleHits: clause.ruleHits || [],
      },
    });

    console.log(
      `[RevisionFeedback] Recorded ${feedback.action} for ${feedback.revisionTier} edit on clause ${clauseId}`
    );

    // Process for learning (future: ML/pattern extraction)
    await this.processFeedbackForLearning(clauseId, clause, feedback, userId, organizationId);
  }

  /**
   * Get feedback statistics for an analysis
   */
  async getFeedbackStats(analysisId: string, organizationId: string): Promise<FeedbackStats> {
    // Get all feedback for this analysis, scoped to the caller's org via the
    // analysis -> contract -> organization relation. An analysis in another org
    // matches nothing here and returns zeroed stats rather than leaking cross-tenant.
    const allFeedback = await prisma.clauseRevisionFeedback.findMany({
      where: {
        analysisId,
        analysis: { contract: { organizationId } },
      },
      select: {
        revisionTier: true,
        action: true,
        clauseType: true,
      },
    });

    // Calculate stats
    const safeFeedback = allFeedback.filter((f) => f.revisionTier === "safe");
    const stretchFeedback = allFeedback.filter((f) => f.revisionTier === "stretch");

    const safeAccepted = safeFeedback.filter((f) => f.action === "accepted" || f.action === "modified").length;
    const stretchAccepted = stretchFeedback.filter((f) => f.action === "accepted" || f.action === "modified").length;

    // Calculate acceptance rates by clause type and revision tier
    const patternStats = new Map<string, { total: number; accepted: number }>();

    for (const fb of allFeedback) {
      if (!fb.clauseType) continue;

      const key = `${fb.clauseType}:${fb.revisionTier}`;
      const existing = patternStats.get(key) || { total: 0, accepted: 0 };

      existing.total += 1;
      if (fb.action === "accepted" || fb.action === "modified") {
        existing.accepted += 1;
      }

      patternStats.set(key, existing);
    }

    // Convert to sorted array
    const topAcceptedPatterns = Array.from(patternStats.entries())
      .map(([key, stats]) => {
        const [clauseType, editStrategy] = key.split(":");
        return {
          clauseType,
          editStrategy,
          acceptanceRate: stats.total > 0 ? Math.round((stats.accepted / stats.total) * 100) : 0,
        };
      })
      .sort((a, b) => b.acceptanceRate - a.acceptanceRate)
      .slice(0, 5);

    return {
      totalFeedback: allFeedback.length,
      acceptanceByTier: {
        safe: {
          total: safeFeedback.length,
          accepted: safeAccepted,
          acceptanceRate: safeFeedback.length > 0 ? Math.round((safeAccepted / safeFeedback.length) * 100) : 0,
        },
        stretch: {
          total: stretchFeedback.length,
          accepted: stretchAccepted,
          acceptanceRate: stretchFeedback.length > 0 ? Math.round((stretchAccepted / stretchFeedback.length) * 100) : 0,
        },
      },
      topAcceptedPatterns,
    };
  }

  /**
   * Process feedback for future learning
   * NOW WIRED to TrainingExampleService and EventService!
   */
  private async processFeedbackForLearning(
    clauseId: string,
    clause: any,
    feedback: RevisionFeedback,
    userId: string,
    organizationId: string
  ): Promise<void> {
    // organizationId and userId are the caller's, threaded from the authenticated
    // request. The prior code read `Analysis.userId` (a column that does not exist
    // — a runtime Prisma error) and then used that userId as the organizationId,
    // which both crashed this path and corrupted tenant attribution on AIEvents.
    this.eventService.recordFeedback(
      {
        organizationId,
        analysisId: clause.analysisId,
        clauseId,
        userId,
      },
      {
        feedbackType: "revision_feedback",
        accepted: feedback.action === "accepted" || feedback.action === "modified",
        comment: feedback.userComment,
      }
    );

    // Create training example if user modified the AI output
    if (feedback.action === "modified" && feedback.modifiedText) {
      const suggestedText = feedback.revisionTier === "safe"
        ? clause.safeEditText
        : clause.stretchEditText;

      try {
        await this.trainingExampleService.createFromFeedback({
          taskType: "negotiation",
          inputText: clause.text,
          clauseType: clause.clauseType,
          contextData: {
            riskScore: clause.adjustedRiskScore,
            ruleHits: clause.ruleHits,
            tier: feedback.revisionTier,
          },
          aiOutput: { suggestedText: suggestedText || "" },
          goldOutput: { suggestedText: feedback.modifiedText },
          sourceType: "user_override",
          sourceClauseId: clauseId,
          sourceUserId: userId,
          sourceOrgId: organizationId,
          notes: feedback.userComment,
        });

        console.log(
          `[RevisionFeedback] Created training example from modified ${clause.clauseType} clause`
        );
      } catch (error) {
        console.error(`[RevisionFeedback] Failed to create training example:`, error);
      }
    }

    // Log acceptance patterns for analysis
    if (feedback.action === "accepted") {
      console.log(
        `[RevisionFeedback] Accepted: ${clause.clauseType} + ${feedback.revisionTier} tier`
      );
      // TODO: Update IndustryBestPractice success counters here
    }

    if (feedback.action === "rejected") {
      console.log(
        `[RevisionFeedback] Rejected: ${clause.clauseType} + ${feedback.revisionTier} tier`
      );
      // Rejection events are already recorded above for pattern analysis
    }
  }
}

// Export singleton instance
export const revisionFeedbackService = new RevisionFeedbackService();
