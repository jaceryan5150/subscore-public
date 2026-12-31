/**
 * Analysis Worker
 * Processes contract analysis jobs from the queue
 */

import { Worker, Job } from "bullmq";
import redisConnection from "./connection";
import {
  AnalyzeContractJobData,
  AnalyzeContractJobResult,
  JobProgress,
} from "./types";
import { ANALYSIS_QUEUE_NAME } from "./analysisQueue";
import { startAnalysis } from "../../agents/orchestrator";
import { logger } from "../../lib/logger";
import { contractRepository } from "../../db/repositories/contractRepository";
import { analysisRepository } from "../../db/repositories/analysisRepository";

/**
 * Process a contract analysis job
 */
async function processAnalysisJob(
  job: Job<AnalyzeContractJobData, AnalyzeContractJobResult>
): Promise<AnalyzeContractJobResult> {
  const { contractId, organizationId, userId, options } = job.data;

  logger.info(`Processing analysis job ${job.id} for contract ${contractId}`);

  try {
    // Update job progress - starting
    await job.updateProgress({
      phase: "Starting",
      step: 0,
      totalSteps: 5,
      message: "Initializing contract analysis...",
      percentage: 0,
    } as JobProgress);

    // Get contract
    const contract = await contractRepository.findByIdForOrg(
      contractId,
      organizationId
    );

    if (!contract) {
      throw new Error(`Contract ${contractId} not found`);
    }

    // Update progress - parsing
    await job.updateProgress({
      phase: "Parsing",
      step: 1,
      totalSteps: 5,
      message: "Extracting text from contract...",
      percentage: 20,
    } as JobProgress);

    // Run the analysis orchestrator
    const analysisResult = await startAnalysis(contractId, userId);

    if (!analysisResult.success) {
      throw new Error(analysisResult.error || "Analysis failed");
    }

    // Update progress - finalizing
    await job.updateProgress({
      phase: "Finalizing",
      step: 5,
      totalSteps: 5,
      message: "Analysis complete!",
      percentage: 100,
    } as JobProgress);

    logger.info(`Analysis job ${job.id} completed successfully`);

    // Note: contract.analyzed substrate event is triggered automatically via PG trigger
    // when the orchestrator updates contract.status to "completed" (line 353 of orchestrator.ts).
    // The pgListener maps contracts.updated + new_status="completed" → contract.analyzed,
    // which dispatches the surface-risk-on-project handler in the server process.

    return {
      analysisId: analysisResult.analysisId,
      contractId,
      status: "success",
      completedPhases: [
        "parsing",
        "clauseTyping",
        "riskAssessment",
        "negotiation",
        "summarization",
      ],
    };
  } catch (error) {
    logger.error(`Analysis job ${job.id} failed:`, error);

    // Update contract status to failed
    try {
      await contractRepository.update(contractId, {
        status: "failed",
      });
    } catch (updateError) {
      logger.error("Failed to update contract status:", updateError);
    }

    throw error;
  }
}

/**
 * Create and start the worker
 */
export function startAnalysisWorker() {
  const worker = new Worker<AnalyzeContractJobData, AnalyzeContractJobResult>(
    ANALYSIS_QUEUE_NAME,
    processAnalysisJob,
    {
      connection: redisConnection,
      concurrency: 2, // Process up to 2 jobs concurrently
      limiter: {
        max: 10, // Max 10 jobs
        duration: 60000, // Per 60 seconds
      },
    }
  );

  // Worker event listeners
  worker.on("ready", () => {
    logger.info("Analysis worker is ready and waiting for jobs");
  });

  worker.on("active", (job) => {
    logger.info(`Worker started processing job ${job.id}`);
  });

  worker.on("completed", (job, result) => {
    logger.info(
      `Worker completed job ${job.id} - Analysis: ${result.analysisId}`
    );
  });

  worker.on("failed", (job, error) => {
    logger.error(`Worker failed to process job ${job?.id}:`, error.message);
  });

  worker.on("error", (error) => {
    logger.error("Worker error:", error);
  });

  // Graceful shutdown
  process.on("SIGTERM", async () => {
    logger.info("SIGTERM received, closing worker...");
    await worker.close();
    process.exit(0);
  });

  process.on("SIGINT", async () => {
    logger.info("SIGINT received, closing worker...");
    await worker.close();
    process.exit(0);
  });

  return worker;
}

// Start worker if this file is run directly
if (require.main === module) {
  logger.info("Starting analysis worker...");
  startAnalysisWorker();
}
