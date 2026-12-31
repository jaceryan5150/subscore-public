/**
 * Contract Controller
 * Handles contract upload and retrieval
 */

import type { Request, Response } from "express";
import { contractRepository } from "../../db/repositories/contractRepository";
import { storageService } from "../../services/storage";
import {
  addAnalysisJob,
  getJobsByContract,
  hasLiveJobForContract,
} from "../../services/queue/analysisQueue";

/**
 * Upload a new contract
 * POST /api/contracts
 */
export async function uploadContract(req: Request, res: Response) {
  try {
    // Verify user is authenticated (set by requireAuth middleware)
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    // Verify file was uploaded
    if (!req.file) {
      return res.status(400).json({ error: "No file uploaded" });
    }

    const file = req.file;
    const { title, gcName, projectName } = req.body;

    // Validate required fields
    if (!title) {
      return res.status(400).json({ error: "Contract title is required" });
    }

    // Validate file type
    const allowedMimeTypes = [
      "application/pdf",
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
      "application/msword",
    ];

    if (!allowedMimeTypes.includes(file.mimetype)) {
      return res.status(400).json({
        error: "Invalid file type. Only PDF and DOCX files are allowed.",
      });
    }

    // Validate file size (10MB max)
    const maxSize = 10 * 1024 * 1024; // 10MB
    if (file.size > maxSize) {
      return res.status(400).json({
        error: "File too large. Maximum size is 10MB.",
      });
    }

    // Upload file to storage
    const storageResult = await storageService.uploadFile(
      file,
      req.user.organizationId,
    );

    // Create contract record in database
    const contract = await contractRepository.create({
      organizationId: req.user.organizationId,
      uploadedByUserId: req.user.userId,
      title,
      gcName: gcName || undefined,
      projectName: projectName || undefined,
      sourceFileUrl: storageResult.fileKey, // Use fileKey as sourceFileUrl for local storage
      fileType: storageResult.mimeType,
      fileSizeBytes: storageResult.size,
    });

    return res.status(201).json(contract);
  } catch (error) {
    console.error("Contract upload error:", error);
    return res.status(500).json({
      error: "Failed to upload contract",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Get all contracts for the user's organization
 * GET /api/contracts
 */
export async function listContracts(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const contracts = await contractRepository.listByOrganization(
      req.user.organizationId,
    );

    return res.status(200).json(contracts);
  } catch (error) {
    console.error("List contracts error:", error);
    return res.status(500).json({
      error: "Failed to retrieve contracts",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Get a single contract by ID
 * GET /api/contracts/:id
 */
export async function getContract(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { id } = req.params;

    const contract = await contractRepository.findByIdForOrg(
      id,
      req.user.organizationId,
    );

    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    return res.status(200).json(contract);
  } catch (error) {
    console.error("Get contract error:", error);
    return res.status(500).json({
      error: "Failed to retrieve contract",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Update contract (e.g., link to project)
 * PATCH /api/contracts/:id
 */
export async function updateContract(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { id } = req.params;

    const contract = await contractRepository.findByIdForOrg(
      id,
      req.user.organizationId,
    );

    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    const { title, gcName, projectName } = req.body;
    const updated = await contractRepository.update(id, {
      ...(title !== undefined && { title }),
      ...(gcName !== undefined && { gcName }),
      ...(projectName !== undefined && { projectName }),
    });

    return res.status(200).json(updated);
  } catch (error) {
    console.error("Update contract error:", error);
    return res.status(500).json({
      error: "Failed to update contract",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Delete a contract
 * DELETE /api/contracts/:id
 */
export async function deleteContract(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { id } = req.params;

    // Get contract to verify ownership and get file key
    const contract = await contractRepository.findByIdForOrg(
      id,
      req.user.organizationId,
    );

    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    // Delete file from storage
    await storageService.deleteFile(contract.sourceFileUrl);

    // Delete contract from database (ownership already verified above)
    await contractRepository.delete(id);

    return res.status(204).send();
  } catch (error) {
    console.error("Delete contract error:", error);
    return res.status(500).json({
      error: "Failed to delete contract",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Trigger analysis for a contract
 * POST /api/contracts/:id/analyze
 */
export async function analyzeContract(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { id } = req.params;

    // Verify contract exists and belongs to user's org
    const contract = await contractRepository.findByIdForOrg(
      id,
      req.user.organizationId,
    );

    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    // Re-entry guard — with a self-healing recovery for a STALE "in_progress" lock.
    // D3/D4 recovery: a cancel (which only removes the job) or a mid-flight worker
    // crash can leave contract.status = "in_progress" with no live job, which a hard
    // 409 made PERMANENTLY unrecoverable. Block only when a live job actually exists
    // for this contract; otherwise the lock is stale — log and reclaim (fall through to
    // re-enqueue below). The full cancel state-reset + idempotent-retry redesign is
    // tracked as D2/D3; this is the minimal, safe recovery that unbricks stale locks.
    if (contract.status === "in_progress") {
      const live = await hasLiveJobForContract(id, req.user.organizationId);
      if (live) {
        return res.status(409).json({
          error: "Analysis already in progress for this contract",
        });
      }
      console.warn(
        `[analyzeContract] contract ${id} was stuck in_progress with no live job ` +
          `(cancelled or crashed mid-flight) — reclaiming and re-analyzing.`,
      );
    }

    // D1 fix: enqueue FIRST, and mark in_progress only if the enqueue succeeded.
    // Previously status was set to "in_progress" BEFORE the enqueue; when Redis is
    // down (the explicitly supported demo/dev mode) addAnalysisJob throws, the catch
    // returned 500 with no rollback, and the 409 guard above then blocked every future
    // attempt — a single failed click bricked the contract. On enqueue failure we now
    // leave contract.status unchanged and return 503, so the contract stays
    // re-analyzable. The worker's orchestrator also sets contract.status =
    // "in_progress" atomically when it actually starts (orchestrator.ts TRANSACTION
    // 1), so the controller write is a fast-path for the 409 guard, not the source of
    // truth. (A reclaim path for rows stranded by a mid-flight worker crash is tracked
    // under D4's stuck-analysis reconciler.)
    console.log(`Adding analysis job to queue for contract ${id}`);
    let jobId: string;
    try {
      jobId = await addAnalysisJob({
        contractId: id,
        organizationId: req.user.organizationId,
        userId: req.user.userId,
        options: req.body.options,
      });
    } catch (enqueueError) {
      console.error("Failed to enqueue analysis job:", enqueueError);
      return res.status(503).json({
        error: "Analysis queue unavailable",
        message:
          enqueueError instanceof Error ? enqueueError.message : "Unknown error",
      });
    }

    // Enqueue succeeded — mark in_progress (idempotent with the worker's own write).
    await contractRepository.update(id, { status: "in_progress" });

    return res.status(202).json({
      message: "Analysis started",
      jobId,
      contract: {
        id: contract.id,
        status: "in_progress",
      },
    });
  } catch (error) {
    console.error("Analyze contract error:", error);
    return res.status(500).json({
      error: "Failed to start analysis",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}

/**
 * Get all analysis jobs for a contract
 * GET /api/contracts/:id/jobs
 */
export async function getContractJobs(req: Request, res: Response) {
  try {
    if (!req.user) {
      return res.status(401).json({ error: "Authentication required" });
    }

    const { id } = req.params;

    // Verify contract exists and belongs to user's org
    const contract = await contractRepository.findByIdForOrg(
      id,
      req.user.organizationId,
    );

    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    // Get all jobs for this contract from the queue (org-scoped defense-in-depth)
    const jobs = await getJobsByContract(id, req.user.organizationId);

    return res.status(200).json({
      contractId: id,
      jobs,
      count: jobs.length,
    });
  } catch (error) {
    console.error("Get contract jobs error:", error);
    return res.status(500).json({
      error: "Failed to retrieve contract jobs",
      message: error instanceof Error ? error.message : "Unknown error",
    });
  }
}
