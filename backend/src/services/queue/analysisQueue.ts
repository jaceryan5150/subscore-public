/**
 * Analysis Queue Service
 * Manages contract analysis job queue using BullMQ
 *
 * Gracefully degrades when Redis is unavailable — CRUD API works,
 * but analysis jobs cannot be queued. This allows the app to start
 * without Redis for demo/development scenarios.
 */

import { Queue, QueueEvents } from "bullmq";
import redisConnection from "./connection";
import {
  AnalyzeContractJobData,
  AnalyzeContractJobResult,
  JobProgress,
} from "./types";
import { logger } from "../../lib/logger";

// Queue name
export const ANALYSIS_QUEUE_NAME = "contract-analysis";

// Lazy-initialized queue instances — null if Redis unavailable
let _analysisQueue: Queue<AnalyzeContractJobData, AnalyzeContractJobResult> | null = null;
let _analysisQueueEvents: QueueEvents | null = null;
let _redisAvailable: boolean | null = null;

function getQueue(): Queue<AnalyzeContractJobData, AnalyzeContractJobResult> | null {
  if (_redisAvailable === false) return null;

  if (!_analysisQueue) {
    try {
      _analysisQueue = new Queue<AnalyzeContractJobData, AnalyzeContractJobResult>(
        ANALYSIS_QUEUE_NAME,
        {
          connection: { ...redisConnection, maxRetriesPerRequest: null },
          defaultJobOptions: {
            attempts: 3,
            backoff: { type: "exponential", delay: 5000 },
            removeOnComplete: { age: 24 * 3600, count: 100 },
            removeOnFail: { age: 7 * 24 * 3600, count: 500 },
          },
        },
      );
      _redisAvailable = true;
      logger.info("[Queue] BullMQ analysis queue initialized");
    } catch (err) {
      _redisAvailable = false;
      logger.warn("[Queue] Redis unavailable — analysis queue disabled. CRUD API will work normally.");
      return null;
    }
  }
  return _analysisQueue;
}

function getQueueEvents(): QueueEvents | null {
  if (_redisAvailable === false) return null;

  if (!_analysisQueueEvents) {
    try {
      _analysisQueueEvents = new QueueEvents(ANALYSIS_QUEUE_NAME, {
        connection: { ...redisConnection, maxRetriesPerRequest: null },
      });

      _analysisQueueEvents.on("completed", ({ jobId }) => {
        logger.info(`Job ${jobId} completed`);
      });

      _analysisQueueEvents.on("failed", ({ jobId, failedReason }) => {
        logger.error(`Job ${jobId} failed:`, failedReason);
      });

      _analysisQueueEvents.on("progress", ({ jobId, data }) => {
        const progress = data as JobProgress;
        logger.info(`Job ${jobId} progress: ${progress.percentage}% - ${progress.message}`);
      });
    } catch {
      return null;
    }
  }
  return _analysisQueueEvents;
}

// Export for backward compatibility — lazily accessed
export const analysisQueue = new Proxy({} as Queue<AnalyzeContractJobData, AnalyzeContractJobResult>, {
  get(_target, prop) {
    const q = getQueue();
    if (!q) throw new Error("Analysis queue unavailable — Redis not connected");
    return (q as any)[prop];
  },
});

export const analysisQueueEvents = new Proxy({} as QueueEvents, {
  get(_target, prop) {
    const qe = getQueueEvents();
    if (!qe) throw new Error("Queue events unavailable — Redis not connected");
    return (qe as any)[prop];
  },
});

/**
 * Add a contract analysis job to the queue
 */
export async function addAnalysisJob(
  data: AnalyzeContractJobData,
): Promise<string> {
  const queue = getQueue();
  if (!queue) {
    throw new Error("Analysis queue unavailable — Redis not connected. Cannot queue analysis jobs.");
  }

  const job = await queue.add("analyze-contract", data, {
    jobId: `analysis-${data.contractId}-${Date.now()}`,
    priority: 10,
  });

  logger.info(`Added analysis job ${job.id} for contract ${data.contractId}`);
  return job.id!;
}

/**
 * Get job status.
 *
 * Tenant isolation: callers MUST pass the requesting org; a job owned by another
 * org is treated as "not found" (returns null), identical to a genuinely missing
 * job, so there is no cross-tenant enumeration oracle. The ownership gate lives
 * here — the queue is the single chokepoint every caller inherits — rather than
 * in each controller, so a future caller cannot forget it.
 */
export async function getJobStatus(jobId: string, organizationId: string) {
  const queue = getQueue();
  if (!queue) return null;

  const job = await queue.getJob(jobId);
  // Fail closed: a falsy caller org never matches (deny-on-undefined, not wildcard).
  if (!organizationId || !job || job.data?.organizationId !== organizationId) return null;

  const state = await job.getState();
  const progress = job.progress as JobProgress | undefined;

  return {
    id: job.id,
    state,
    progress: progress || null,
    data: job.data,
    result: job.returnvalue || null,
    failedReason: job.failedReason || null,
    attemptsMade: job.attemptsMade,
    processedOn: job.processedOn,
    finishedOn: job.finishedOn,
  };
}

/**
 * Cancel a job
 */
export async function cancelJob(jobId: string, organizationId: string): Promise<boolean> {
  const queue = getQueue();
  if (!queue) return false;

  const job = await queue.getJob(jobId);
  // Another org's job is indistinguishable from a missing one (no oracle).
  // Fail closed: a falsy caller org never matches (deny-on-undefined, not wildcard).
  if (!organizationId || !job || job.data?.organizationId !== organizationId) return false;

  await job.remove();
  logger.info(`Cancelled job ${jobId}`);
  return true;
}

/**
 * Retry a failed job
 */
export interface RetryJobResult {
  success: boolean;
  newJobId?: string;
  error?: string;
  message?: string;
  statusCode?: number;
}

export async function retryJob(jobId: string, organizationId: string): Promise<RetryJobResult> {
  const queue = getQueue();
  if (!queue) {
    return { success: false, error: "Queue unavailable", statusCode: 503 };
  }

  const job = await queue.getJob(jobId);
  // Ownership is checked BEFORE job state so a cross-org caller cannot probe
  // another org's job state (a 400-vs-404 oracle). Not-owned === not-found (404).
  // Fail closed: a falsy caller org never matches (deny-on-undefined, not wildcard).
  if (!organizationId || !job || job.data?.organizationId !== organizationId) {
    return { success: false, error: "Job not found", message: `No job found with ID: ${jobId}`, statusCode: 404 };
  }

  const state = await job.getState();
  if (state !== "failed") {
    return { success: false, error: "Invalid job state", message: `Job is in '${state}' state.`, statusCode: 400 };
  }

  const newJobId = await addAnalysisJob(job.data);
  logger.info(`Retried job ${jobId} -> new job ${newJobId}`);
  return { success: true, newJobId };
}

/**
 * Get all jobs for a specific contract
 */
export async function getJobsByContract(contractId: string, organizationId: string) {
  const queue = getQueue();
  if (!queue) return [];

  const [waiting, active, completed, failed] = await Promise.all([
    queue.getJobs(["waiting"]),
    queue.getJobs(["active"]),
    queue.getJobs(["completed"], 0, 50),
    queue.getJobs(["failed"], 0, 50),
  ]);

  const allJobs = [...waiting, ...active, ...completed, ...failed];
  // Defense-in-depth: filter by org as well as contract. The sole caller already
  // verifies contract ownership (findByIdForOrg), but scoping here keeps the queue
  // the single authority and closes the latent gap if a new caller is ever wired.
  const contractJobs = allJobs.filter(
    (job) =>
      !!organizationId &&
      job.data.contractId === contractId &&
      job.data.organizationId === organizationId,
  );

  const jobSummaries = await Promise.all(
    contractJobs.map(async (job) => {
      const state = await job.getState();
      const progress = job.progress as JobProgress | undefined;
      return {
        id: job.id,
        state,
        progress: progress || null,
        attemptsMade: job.attemptsMade,
        createdAt: job.timestamp,
        processedOn: job.processedOn,
        finishedOn: job.finishedOn,
        failedReason: job.failedReason || null,
      };
    }),
  );

  jobSummaries.sort((a, b) => (b.createdAt || 0) - (a.createdAt || 0));
  return jobSummaries;
}

/**
 * Does a non-terminal ("live") job exist for this contract?
 *
 * Used by the analyze re-entry guard to tell a genuinely in-progress analysis apart
 * from a STALE "in_progress" lock left behind by a cancel (which only removes the job)
 * or a mid-flight worker crash. Checks every non-terminal BullMQ v5 state — incl.
 * delayed/prioritized, so a job between backoff retries still counts as live. Returns
 * false when the queue is unavailable (nothing can be running) or the caller org is
 * falsy; a false only RELAXES the 409, so failing to find a job never blocks.
 */
export async function hasLiveJobForContract(
  contractId: string,
  organizationId: string,
): Promise<boolean> {
  const queue = getQueue();
  if (!queue || !organizationId) return false;

  const liveJobs = await queue.getJobs([
    "active",
    "waiting",
    "delayed",
    "prioritized",
    "waiting-children",
    "paused",
  ]);

  return liveJobs.some(
    (job) =>
      job?.data?.contractId === contractId &&
      job?.data?.organizationId === organizationId,
  );
}

/**
 * Get queue metrics
 */
export async function getQueueMetrics(organizationId: string) {
  const queue = getQueue();
  if (!queue) {
    return { waiting: 0, active: 0, completed: 0, failed: 0, delayed: 0, total: 0 };
  }

  // Tenant isolation: BullMQ's *Count() helpers are queue-global and would leak
  // other tenants' activity volume to any authenticated user. Pull jobs per state
  // and count only those owned by the caller's org. Bounded by the queue's
  // removeOnComplete/removeOnFail retention caps.
  const [waiting, active, completed, failed, delayed] = await Promise.all([
    queue.getJobs(["waiting"]),
    queue.getJobs(["active"]),
    queue.getJobs(["completed"], 0, 500),
    queue.getJobs(["failed"], 0, 500),
    queue.getJobs(["delayed"]),
  ]);

  const mine = (jobs: { data?: AnalyzeContractJobData }[]) =>
    jobs.filter((job) => !!organizationId && job.data?.organizationId === organizationId).length;

  const w = mine(waiting);
  const a = mine(active);
  const c = mine(completed);
  const f = mine(failed);
  const d = mine(delayed);

  return { waiting: w, active: a, completed: c, failed: f, delayed: d, total: w + a + c + f + d };
}

/**
 * Queue health check
 */
export async function getQueueHealth() {
  const queue = getQueue();
  if (!queue) {
    return { status: "degraded", message: "Redis unavailable — analysis queue disabled" };
  }

  try {
    await queue.waitUntilReady();
    return { status: "ok" };
  } catch (error) {
    return { status: "unhealthy", error: error instanceof Error ? error.message : "Unknown error" };
  }
}

// Graceful shutdown
process.on("SIGTERM", async () => {
  logger.info("SIGTERM received, closing queue connection...");
  if (_analysisQueue) await _analysisQueue.close();
  if (_analysisQueueEvents) await _analysisQueueEvents.close();
  process.exit(0);
});
