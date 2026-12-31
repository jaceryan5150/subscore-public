/**
 * Feedback Controller
 * API endpoints for surgical edit feedback collection
 */

import type { Request, Response } from "express";
import { z } from "zod";
import { revisionFeedbackService } from "../../services/feedback/revisionFeedbackService";

// Validation schema for feedback submission
const SubmitFeedbackSchema = z.object({
  revisionTier: z.enum(["safe", "stretch", "custom", "none"]),
  action: z.enum(["accepted", "rejected", "modified", "dismissed"]),
  modifiedText: z.string().optional(),
  userComment: z.string().optional(),
});

/**
 * Submit feedback on a surgical edit
 * POST /api/clauses/:clauseId/feedback
 */
export async function submitRevisionFeedback(
  req: Request,
  res: Response
): Promise<void> {
  try {
    const { clauseId } = req.params;

    if (!clauseId) {
      res.status(400).json({
        error: "Clause ID is required",
      });
      return;
    }

    // Get authenticated user
    if (!req.user?.userId) {
      res.status(401).json({
        error: "Authentication required",
      });
      return;
    }

    const userId = req.user.userId;
    const organizationId = req.user.organizationId;

    // Validate request body
    const parseResult = SubmitFeedbackSchema.safeParse(req.body);

    if (!parseResult.success) {
      res.status(400).json({
        error: "Invalid feedback data",
        details: parseResult.error.errors,
      });
      return;
    }

    const feedback = parseResult.data;

    // Validate modified text if action is "modified"
    if (feedback.action === "modified" && !feedback.modifiedText) {
      res.status(400).json({
        error: "Modified text is required when action is 'modified'",
      });
      return;
    }

    // Record feedback (org-scoped: cross-tenant clauses resolve to a 404)
    await revisionFeedbackService.recordFeedback(clauseId, userId, organizationId, feedback);

    res.status(201).json({
      success: true,
      message: "Feedback recorded successfully",
    });
  } catch (error) {
    console.error("[FeedbackController] Error submitting feedback:", error);

    if (error instanceof Error && error.message.includes("not found")) {
      res.status(404).json({
        error: "Clause not found",
      });
      return;
    }

    res.status(500).json({
      error: "Failed to submit feedback",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Get feedback statistics for an analysis
 * GET /api/analyses/:analysisId/feedback-stats
 */
export async function getClauseFeedbackStats(
  req: Request,
  res: Response
): Promise<void> {
  try {
    if (!req.user) {
      res.status(401).json({
        error: "Authentication required",
      });
      return;
    }

    const { analysisId } = req.params;

    if (!analysisId) {
      res.status(400).json({
        error: "Analysis ID is required",
      });
      return;
    }

    const stats = await revisionFeedbackService.getFeedbackStats(
      analysisId,
      req.user.organizationId
    );

    res.status(200).json(stats);
  } catch (error) {
    console.error("[FeedbackController] Error fetching stats:", error);

    res.status(500).json({
      error: "Failed to fetch feedback statistics",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}
