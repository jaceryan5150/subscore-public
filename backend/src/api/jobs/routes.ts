/**
 * Jobs Routes
 * API routes for job management and monitoring
 */

import { Router } from "express";
import { requireAuth } from "../../middleware/auth";
import * as jobsController from "./jobsController";

const router = Router();

// All job routes require authentication
router.use(requireAuth);

/**
 * GET /api/jobs - Get queue metrics
 * Returns overall queue statistics (waiting, active, completed, failed counts)
 */
/**
 * GET /api/jobs/health - Queue connectivity and readiness
 */
router.get("/health", jobsController.getHealth);

router.get("/", jobsController.getMetrics);

/**
 * GET /api/jobs/:jobId - Get specific job status
 * Returns detailed status of a single job including progress, state, and result
 */
router.get("/:jobId", jobsController.getStatus);

/**
 * DELETE /api/jobs/:jobId - Cancel a job
 * Removes a waiting or active job from the queue
 */
router.delete("/:jobId", jobsController.cancel);

/**
 * POST /api/jobs/:jobId/retry - Retry a failed job
 * Creates a new job with the same data as the failed job
 */
router.post("/:jobId/retry", jobsController.retry);

export default router;
