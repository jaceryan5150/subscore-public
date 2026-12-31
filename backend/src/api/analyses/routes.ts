/**
 * Analysis Routes
 * API routes for analyses and clauses
 */

import { Router } from "express";
import { requireAuth } from "../../middleware/auth";
import {
  listAnalysesByContract,
  getAnalysis,
  listClausesByAnalysis,
  getClause,
} from "./analysisController";
import {
  submitRevisionFeedback,
  getClauseFeedbackStats,
} from "./feedbackController";

const router = Router();

// All routes require authentication
router.use(requireAuth);

// Analysis routes
router.get("/contracts/:contractId/analyses", listAnalysesByContract);
router.get("/analyses/:analysisId", getAnalysis);
router.get("/analyses/:analysisId/clauses", listClausesByAnalysis);

// Clause routes
router.get("/clauses/:clauseId", getClause);

// Feedback routes
router.post("/clauses/:clauseId/feedback", submitRevisionFeedback);
router.get("/analyses/:analysisId/feedback-stats", getClauseFeedbackStats);

export default router;
