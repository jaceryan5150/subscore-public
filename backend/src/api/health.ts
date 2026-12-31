import { Router } from "express";
import prisma from "../db/client";
import { getQueueHealth } from "../services/queue/analysisQueue";
import { getCorrelationId } from "../middleware/correlationId";

const router = Router();

// ========================================
// Types
// ========================================

interface ServiceStatus {
  status: "ok" | "degraded" | "down";
  latencyMs?: number;
  error?: string;
}

interface DetailedHealthStatus {
  status: "ok" | "degraded" | "down";
  timestamp: string;
  uptime: number;
  version: string;
  correlationId: string;
  services: {
    database: ServiceStatus;
    redis: ServiceStatus;
  };
}

// ========================================
// Helper Functions
// ========================================

/**
 * Check database connectivity
 */
async function checkDatabase(): Promise<ServiceStatus> {
  const start = Date.now();
  try {
    await prisma.$queryRaw`SELECT 1`;
    return {
      status: "ok",
      latencyMs: Date.now() - start,
    };
  } catch (error) {
    return {
      status: "down",
      latencyMs: Date.now() - start,
      error: error instanceof Error ? error.message : "Unknown error",
    };
  }
}

/**
 * Check Redis connectivity via queue
 */
async function checkRedis(): Promise<ServiceStatus> {
  const start = Date.now();
  try {
    const health = await getQueueHealth();
    return {
      status: health.status === "ok" ? "ok" : "down",
      latencyMs: Date.now() - start,
      error: health.error,
    };
  } catch (error) {
    return {
      status: "down",
      latencyMs: Date.now() - start,
      error: error instanceof Error ? error.message : "Unknown error",
    };
  }
}

// ========================================
// Routes
// ========================================

/**
 * GET /api/health
 * Simple health check for load balancers
 * Always returns quickly, even if services are degraded
 */
router.get("/", (_req, res) => {
  res.status(200).json({
    status: "ok",
    timestamp: new Date().toISOString(),
  });
});

/**
 * GET /api/health/live
 * Kubernetes liveness probe
 * Returns 200 if the process is running
 */
router.get("/live", (_req, res) => {
  res.status(200).json({
    status: "ok",
    timestamp: new Date().toISOString(),
  });
});

/**
 * GET /api/health/ready
 * Kubernetes readiness probe
 * Returns 200 if the service can handle requests
 * Returns 503 if database is unavailable
 */
router.get("/ready", async (_req, res) => {
  const dbStatus = await checkDatabase();

  if (dbStatus.status !== "ok") {
    return res.status(503).json({
      status: "not_ready",
      timestamp: new Date().toISOString(),
      reason: "Database unavailable",
    });
  }

  res.status(200).json({
    status: "ready",
    timestamp: new Date().toISOString(),
  });
});

/**
 * GET /api/health/detailed
 * Comprehensive health check with service status
 * For monitoring dashboards and debugging
 */
router.get("/detailed", async (_req, res) => {
  const correlationId = getCorrelationId();

  // Check all services in parallel
  const [dbStatus, redisStatus] = await Promise.all([
    checkDatabase(),
    checkRedis(),
  ]);

  // Determine overall status
  let overallStatus: "ok" | "degraded" | "down" = "ok";

  if (dbStatus.status === "down") {
    overallStatus = "down";
  } else if (redisStatus.status === "down") {
    overallStatus = "degraded"; // App can function without Redis (with limitations)
  }

  const response: DetailedHealthStatus = {
    status: overallStatus,
    timestamp: new Date().toISOString(),
    uptime: process.uptime(),
    version: process.env.APP_VERSION || "0.1.0",
    correlationId,
    services: {
      database: dbStatus,
      redis: redisStatus,
    },
  };

  const statusCode = overallStatus === "down" ? 503 : 200;
  res.status(statusCode).json(response);
});

export default router;
