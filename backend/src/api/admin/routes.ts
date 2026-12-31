/**
 * Admin Routes
 * Administrative API routes (admin users only)
 *
 * Includes:
 * - Analytics & Metrics for meta-learning dashboard
 * - Clause browsing and training example management
 * - Feedback review system
 * - System oversight
 */

import { Router } from "express";
import { requireAuth, requireAdmin } from "../../middleware/auth";
import {
  // Analytics & Metrics
  getAnalytics,
  listAllClauses,
  getClauseDetail,
  addClauseFeedback,
  listFeedback,
  listTrainingExamples,
  addTrainingExample,
  // Original endpoints
  listAllAnalyses,
  getSystemStats,
  listRulesets,
  getRecentErrors,
} from "./adminController";

const router = Router();

// All routes require authentication AND admin role
router.use(requireAuth);
router.use(requireAdmin);

// ========================================
// Analytics & Meta-Learning Dashboard
// ========================================
router.get("/analytics", getAnalytics);

// ========================================
// Clause Library & Training
// ========================================
router.get("/clauses", listAllClauses);
router.get("/clauses/:id", getClauseDetail);
router.post("/clauses/:id/feedback", addClauseFeedback);

// ========================================
// Feedback Review
// ========================================
router.get("/feedback", listFeedback);

// ========================================
// Training Examples (Gold Standard)
// ========================================
router.get("/training-examples", listTrainingExamples);
router.post("/training-examples", addTrainingExample);

// ========================================
// System Oversight (Original)
// ========================================
router.get("/analyses", listAllAnalyses);
router.get("/stats", getSystemStats);
router.get("/rulesets", listRulesets);
router.get("/recent-errors", getRecentErrors);

export default router;
