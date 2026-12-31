/**
 * Checkpoint Repository
 * Data access layer for analysis checkpoints — per-phase snapshots of pipeline
 * state, written for observability and audit of a run's progression.
 *
 * NOTE: these are progress snapshots, NOT resume points. Automated resume-replay
 * from the latest checkpoint is not implemented — `findLatest` exists but is not
 * wired into the orchestrator, so a failed run is re-run from the start, not resumed.
 * Wiring true resume is future work (tracked as D4 in HARDENING-TODO.md).
 */

import type { AnalysisCheckpoint, ContractReviewState } from "@subscore/common";
import prisma from "../client";

export interface CreateCheckpointData {
  analysisId: string;
  phase: string;
  state: ContractReviewState;
}

export class CheckpointRepository {
  /**
   * Save a checkpoint
   */
  async save(data: CreateCheckpointData): Promise<AnalysisCheckpoint> {
    const stateSnapshot = JSON.stringify(data.state);

    const checkpoint = await prisma.analysisCheckpoint.create({
      data: {
        analysisId: data.analysisId,
        phase: data.phase,
        stateSnapshot,
      },
    });

    return this.mapToCheckpoint(checkpoint);
  }

  /**
   * Find checkpoint by ID
   */
  async findById(id: string): Promise<AnalysisCheckpoint | null> {
    const checkpoint = await prisma.analysisCheckpoint.findUnique({
      where: { id },
    });

    return checkpoint ? this.mapToCheckpoint(checkpoint) : null;
  }

  /**
   * Find latest checkpoint for an analysis
   */
  async findLatest(analysisId: string): Promise<AnalysisCheckpoint | null> {
    const checkpoint = await prisma.analysisCheckpoint.findFirst({
      where: { analysisId },
      orderBy: { createdAt: "desc" },
    });

    return checkpoint ? this.mapToCheckpoint(checkpoint) : null;
  }

  /**
   * Find checkpoint by phase
   */
  async findByPhase(
    analysisId: string,
    phase: string
  ): Promise<AnalysisCheckpoint | null> {
    const checkpoint = await prisma.analysisCheckpoint.findFirst({
      where: { analysisId, phase },
      orderBy: { createdAt: "desc" },
    });

    return checkpoint ? this.mapToCheckpoint(checkpoint) : null;
  }

  /**
   * List all checkpoints for an analysis
   */
  async list(analysisId: string): Promise<AnalysisCheckpoint[]> {
    const checkpoints = await prisma.analysisCheckpoint.findMany({
      where: { analysisId },
      orderBy: { createdAt: "asc" },
    });

    return checkpoints.map((c) => this.mapToCheckpoint(c));
  }

  /**
   * Delete checkpoints for an analysis
   */
  async deleteForAnalysis(analysisId: string): Promise<void> {
    await prisma.analysisCheckpoint.deleteMany({
      where: { analysisId },
    });
  }

  /**
   * Get state from checkpoint
   */
  getState(checkpoint: AnalysisCheckpoint): ContractReviewState {
    return JSON.parse(checkpoint.stateSnapshot);
  }

  /**
   * Map Prisma model to domain type
   */
  private mapToCheckpoint(prismaCheckpoint: any): AnalysisCheckpoint {
    return {
      id: prismaCheckpoint.id,
      analysisId: prismaCheckpoint.analysisId,
      phase: prismaCheckpoint.phase,
      stateSnapshot: prismaCheckpoint.stateSnapshot,
      createdAt: prismaCheckpoint.createdAt.toISOString(),
    };
  }
}

// Export singleton instance
export const checkpointRepository = new CheckpointRepository();
