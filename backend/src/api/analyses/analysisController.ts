/**
 * Analysis Controller
 * Handles API requests for contract analyses and clauses
 */

import type { Request, Response } from "express";
import { analysisRepository } from "../../db/repositories/analysisRepository";
import { contractRepository } from "../../db/repositories/contractRepository";
import { parsePagination, validateSort, validateSortOrder } from "../../utils/pagination";

/**
 * GET /api/contracts/:contractId/analyses
 * List all analyses for a contract
 */
export async function listAnalysesByContract(req: Request, res: Response) {
  try {
    const { contractId } = req.params;
    const { limit, offset } = parsePagination(req.query as { limit?: string; offset?: string });

    // Verify contract exists and user has access
    const contract = await contractRepository.findById(contractId);
    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    // Cross-org access is indistinguishable from not-found (no 403 existence oracle).
    if (!req.user || contract.organizationId !== req.user.organizationId) {
      return res.status(404).json({ error: "Contract not found" });
    }

    const { analyses, total } = await analysisRepository.listByContractId(contractId, {
      limit,
      offset,
    });

    res.json({
      analyses,
      total,
      limit,
      offset,
    });
  } catch (error) {
    console.error("Error listing analyses:", error);
    res.status(500).json({ error: "Failed to list analyses" });
  }
}

/**
 * GET /api/analyses/:analysisId
 * Get single analysis with summary
 */
export async function getAnalysis(req: Request, res: Response) {
  try {
    const { analysisId } = req.params;

    const analysis = await analysisRepository.findById(analysisId);
    if (!analysis) {
      return res.status(404).json({ error: "Analysis not found" });
    }

    // Verify contract access
    const contract = await contractRepository.findById(analysis.contractId);
    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    // Cross-org access is indistinguishable from not-found (no 403 existence oracle).
    if (!req.user || contract.organizationId !== req.user.organizationId) {
      return res.status(404).json({ error: "Analysis not found" });
    }

    res.json(analysis);
  } catch (error) {
    console.error("Error getting analysis:", error);
    res.status(500).json({ error: "Failed to get analysis" });
  }
}

/**
 * GET /api/analyses/:analysisId/clauses
 * List clauses for an analysis with filters
 */
export async function listClausesByAnalysis(req: Request, res: Response) {
  try {
    const { analysisId } = req.params;
    const { riskLevel, clauseType } = req.query as {
      riskLevel?: string;
      clauseType?: string;
    };
    const { limit, offset } = parsePagination(req.query as { limit?: string; offset?: string });
    const sortBy = validateSort(req.query.sortBy as string, ["index", "risk", "type"] as const, "index");
    const sortOrder = validateSortOrder(req.query.sortOrder as string, "asc");

    // Verify analysis exists
    const analysis = await analysisRepository.findById(analysisId);
    if (!analysis) {
      return res.status(404).json({ error: "Analysis not found" });
    }

    // Verify contract access
    const contract = await contractRepository.findById(analysis.contractId);
    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    // Cross-org access is indistinguishable from not-found (no 403 existence oracle).
    if (!req.user || contract.organizationId !== req.user.organizationId) {
      return res.status(404).json({ error: "Analysis not found" });
    }

    const { clauses, total } = await analysisRepository.listClausesWithFilters(analysisId, {
      riskLevel,
      clauseType,
      limit,
      offset,
      sortBy,
      sortOrder,
    });

    res.json({
      clauses,
      total,
      limit,
      offset,
      filters: {
        riskLevel,
        clauseType,
        sortBy,
        sortOrder,
      },
    });
  } catch (error) {
    console.error("Error listing clauses:", error);
    res.status(500).json({ error: "Failed to list clauses" });
  }
}

/**
 * GET /api/clauses/:clauseId
 * Get single clause with full details
 */
export async function getClause(req: Request, res: Response) {
  try {
    const { clauseId } = req.params;

    const clause = await analysisRepository.findClauseById(clauseId);
    if (!clause) {
      return res.status(404).json({ error: "Clause not found" });
    }

    // Verify analysis and contract access
    const analysis = await analysisRepository.findById(clause.analysisId);
    if (!analysis) {
      return res.status(404).json({ error: "Analysis not found" });
    }

    const contract = await contractRepository.findById(analysis.contractId);
    if (!contract) {
      return res.status(404).json({ error: "Contract not found" });
    }

    // Cross-org access is indistinguishable from not-found (no 403 existence oracle).
    if (!req.user || contract.organizationId !== req.user.organizationId) {
      return res.status(404).json({ error: "Clause not found" });
    }

    res.json(clause);
  } catch (error) {
    console.error("Error getting clause:", error);
    res.status(500).json({ error: "Failed to get clause" });
  }
}
