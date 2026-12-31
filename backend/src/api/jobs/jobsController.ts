/**
 * Jobs Controller
 * Handles job status queries and queue metrics
 */

import { Request, Response } from "express";
import { getJobStatus, getQueueMetrics, getQueueHealth, cancelJob, retryJob } from "../../services/queue/analysisQueue";
import { logger } from "../../lib/logger";

/**
 * Get status of a specific job
 * GET /api/jobs/:jobId
 *
 * Tenant isolation is enforced in the queue layer: getJobStatus returns null for a
 * job owned by another org, identical to a genuinely missing job, so the 404 here
 * never reveals whether another tenant's job ID exists.
 */
export async function getStatus(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { jobId } = req.params;

    logger.info(`Getting status for job ${jobId}`);

    const status = await getJobStatus(jobId, req.user.organizationId);

    if (!status) {
      return res.status(404).json({
        error: "Job not found",
        message: `No job found with ID: ${jobId}`
      });
    }

    res.json(status);
  } catch (error) {
    logger.error("Get job status error:", error);
    res.status(500).json({
      error: "Failed to get job status",
      message: error instanceof Error ? error.message : "Unknown error"
    });
  }
}

/**
 * Get queue metrics (jobs waiting, active, etc.) scoped to the caller's org
 * GET /api/jobs
 */
export async function getMetrics(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    logger.info("Getting queue metrics");

    const metrics = await getQueueMetrics(req.user.organizationId);

    res.json(metrics);
  } catch (error) {
    logger.error("Get queue metrics error:", error);
    res.status(500).json({
      error: "Failed to get queue metrics",
      message: error instanceof Error ? error.message : "Unknown error"
    });
  }
}

/**
 * Get queue health (redis connectivity + basic readiness)
 * GET /api/jobs/health
 */
export async function getHealth(_req: Request, res: Response) {
  try {
    const health = await getQueueHealth();
    const statusCode = health.status === "ok" ? 200 : 503;
    res.status(statusCode).json(health);
  } catch (error) {
    logger.error("Get queue health error:", error);
    res.status(500).json({
      status: "unhealthy",
      error: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Cancel a specific job
 * DELETE /api/jobs/:jobId
 */
export async function cancel(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { jobId } = req.params;

    logger.info(`Cancelling job ${jobId}`);

    const cancelled = await cancelJob(jobId, req.user.organizationId);

    if (!cancelled) {
      return res.status(404).json({
        error: "Job not found",
        message: `No job found with ID: ${jobId}`
      });
    }

    res.json({
      success: true,
      message: `Job ${jobId} has been cancelled`
    });
  } catch (error) {
    logger.error("Cancel job error:", error);
    res.status(500).json({
      error: "Failed to cancel job",
      message: error instanceof Error ? error.message : "Unknown error"
    });
  }
}

/**
 * Retry a failed job
 * POST /api/jobs/:jobId/retry
 */
export async function retry(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { jobId } = req.params;

    logger.info(`Retrying job ${jobId}`);

    const result = await retryJob(jobId, req.user.organizationId);

    if (!result.success) {
      return res.status(result.statusCode || 400).json({
        error: result.error,
        message: result.message
      });
    }

    res.json({
      success: true,
      message: `Job ${jobId} has been queued for retry`,
      newJobId: result.newJobId
    });
  } catch (error) {
    logger.error("Retry job error:", error);
    res.status(500).json({
      error: "Failed to retry job",
      message: error instanceof Error ? error.message : "Unknown error"
    });
  }
}
