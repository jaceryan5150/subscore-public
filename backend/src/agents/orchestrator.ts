/**
 * Analysis Orchestrator
 * Coordinates the multi-agent analysis pipeline
 *
 * Transaction Strategy:
 * - Wraps database writes in Prisma transactions for atomicity
 * - Each agent phase has its own transaction to avoid long-running locks
 * - LLM calls happen OUTSIDE transactions to prevent blocking
 */

import type {
  ContractReviewState,
  ContractReviewContext,
} from "@subscore/common";
import prisma from "../db/client";
import { contractRepository } from "../db/repositories/contractRepository";
import { analysisRepository } from "../db/repositories/analysisRepository";
import { parsingAgent } from "./parsingAgent";
import { clauseTypingAgent } from "./clauseTypingAgent";
import { riskAssessmentAgent } from "./riskAssessmentAgent";
import { negotiationAgent } from "./negotiationAgent";
import { summarizationAgent } from "./summarizationAgent";

/**
 * Start a new contract analysis
 */
export async function startAnalysis(
  contractId: string,
  userId: string,
): Promise<{
  analysisId: string;
  success: boolean;
  error?: string;
}> {
  try {
    console.log(`[Orchestrator] Starting analysis for contract ${contractId}`);

    // Load contract
    const contract = await contractRepository.findById(contractId);
    if (!contract) {
      throw new Error(`Contract not found: ${contractId}`);
    }

    // TRANSACTION 1: Initialize analysis atomically
    const { analysis, initialState } = await prisma.$transaction(async (tx) => {
      console.log(
        `[Orchestrator] [TX] Creating analysis and initializing state`,
      );

      // Create analysis record
      const analysisRecord = await tx.analysis.create({
        data: {
          contractId,
          status: "not_started",
          mainThemes: [],
          llmModel: "gpt-4-turbo",
          promptVersion: "1.0.0",
          rulesetVersion: "1.0.0",
        },
      });

      // Update contract status to in_progress
      await tx.contract.update({
        where: { id: contractId },
        data: { status: "in_progress" },
      });

      // Update analysis status to in_progress
      await tx.analysis.update({
        where: { id: analysisRecord.id },
        data: { status: "in_progress", startedAt: new Date() },
      });

      // Initialize state
      const state = buildInitialState(contract, analysisRecord.id, userId);

      // Save initial checkpoint
      await tx.analysisCheckpoint.create({
        data: {
          analysisId: analysisRecord.id,
          phase: "init",
          stateSnapshot: JSON.stringify(state),
        },
      });

      console.log(
        `[Orchestrator] [TX] Analysis ${analysisRecord.id} initialized atomically`,
      );

      return {
        analysis: {
          id: analysisRecord.id,
          contractId: analysisRecord.contractId,
          status: analysisRecord.status,
        },
        initialState: state,
      };
    });

    console.log(`[Orchestrator] Created analysis ${analysis.id}`);

    // Run parsing agent (LLM processing - OUTSIDE transaction)
    console.log(`[Orchestrator] Running parsing agent`);
    const parsingResult = await parsingAgent({ state: initialState });

    if (!parsingResult.success) {
      // Mark analysis as failed atomically
      await prisma.$transaction(async (tx) => {
        await tx.analysis.update({
          where: { id: analysis.id },
          data: { status: "failed" },
        });
        await tx.contract.update({
          where: { id: contractId },
          data: { status: "failed" },
        });
      });

      throw new Error(`Parsing failed: ${parsingResult.error}`);
    }

    // TRANSACTION 2: Persist clauses and checkpoint atomically
    await prisma.$transaction(async (tx) => {
      console.log(
        `[Orchestrator] [TX] Persisting ${parsingResult.state.clauses.items.length} clauses`,
      );

      // Persist clauses to database
      const clausesToCreate = parsingResult.state.clauses.items.map(
        (clause) => ({
          analysisId: analysis.id,
          index: clause.index,
          text: clause.text,
          heading: clause.heading,
          pageStart: clause.pageStart,
          pageEnd: clause.pageEnd,
          sectionId: clause.sectionId,
          ruleHits: [],
          tags: [],
          qaFlags: [],
        }),
      );

      await tx.clause.createMany({
        data: clausesToCreate,
      });

      // Save parsing checkpoint
      await tx.analysisCheckpoint.create({
        data: {
          analysisId: analysis.id,
          phase: "parsing",
          stateSnapshot: JSON.stringify(parsingResult.state),
        },
      });

      console.log(
        `[Orchestrator] [TX] Persisted ${clausesToCreate.length} clauses atomically`,
      );
    });

    // Load ALL clauses from the database to get their actual IDs (use repository for
    // proper type mapping).
    //
    // C1 fix: listClauses defaults to { limit: 100 }, which silently truncated the
    // reloaded set on contracts with >100 clauses — clause #101+ was persisted but
    // never typed, risk-scored, or counted in the overall score. Reload the full set
    // explicitly (limit = parsed count) and fail closed on any count mismatch so a
    // partial clause set can never be scored as if it were the whole contract.
    const expectedClauseCount = parsingResult.state.clauses.items.length;
    const { clauses: persistedClauses, total: persistedTotal } =
      await analysisRepository.listClauses(analysis.id, {
        limit: expectedClauseCount,
      });

    if (
      persistedClauses.length !== expectedClauseCount ||
      persistedTotal !== expectedClauseCount
    ) {
      // Match the sibling error paths (parsing/typing/risk/negotiation/summarization):
      // mark BOTH the analysis and the contract failed atomically before throwing, so
      // the mismatch can't leave an orphaned analysis row stranded at "in_progress".
      await prisma.$transaction(async (tx) => {
        await tx.analysis.update({
          where: { id: analysis.id },
          data: { status: "failed" },
        });
        await tx.contract.update({
          where: { id: contractId },
          data: { status: "failed" },
        });
      });

      throw new Error(
        `Clause reload mismatch for analysis ${analysis.id}: parsed ` +
          `${expectedClauseCount}, reloaded ${persistedClauses.length}, db total ` +
          `${persistedTotal} — refusing to score a partial clause set`,
      );
    }

    // Update state with persisted clause IDs. totalCount comes from the repository's
    // real COUNT(*), not the (previously capped) reloaded array length.
    const stateWithPersistedClauses: ContractReviewState = {
      ...parsingResult.state,
      clauses: {
        items: persistedClauses,
        totalCount: persistedTotal,
      },
    };

    // Run clause typing agent (LLM processing - OUTSIDE transaction)
    console.log(`[Orchestrator] Running clause typing agent`);
    const typingResult = await clauseTypingAgent({
      state: stateWithPersistedClauses,
    });

    if (!typingResult.success) {
      // Mark analysis as failed atomically
      await prisma.$transaction(async (tx) => {
        await tx.analysis.update({
          where: { id: analysis.id },
          data: { status: "failed" },
        });
        await tx.contract.update({
          where: { id: contractId },
          data: { status: "failed" },
        });
      });

      throw new Error(`Clause typing failed: ${typingResult.error}`);
    }

    // TRANSACTION 3: Save typing checkpoint atomically
    await prisma.$transaction(async (tx) => {
      console.log(`[Orchestrator] [TX] Saving clause typing checkpoint`);
      await tx.analysisCheckpoint.create({
        data: {
          analysisId: analysis.id,
          phase: "clause_typing",
          stateSnapshot: JSON.stringify(typingResult.state),
        },
      });
    });

    // Run risk assessment agent (LLM processing - OUTSIDE transaction)
    console.log(`[Orchestrator] Running risk assessment agent`);
    const riskResult = await riskAssessmentAgent({ state: typingResult.state });

    if (!riskResult.success) {
      // Mark analysis as failed atomically
      await prisma.$transaction(async (tx) => {
        await tx.analysis.update({
          where: { id: analysis.id },
          data: { status: "failed" },
        });
        await tx.contract.update({
          where: { id: contractId },
          data: { status: "failed" },
        });
      });

      throw new Error(`Risk assessment failed: ${riskResult.error}`);
    }

    // TRANSACTION 4: Save risk checkpoint + update analysis atomically
    await prisma.$transaction(async (tx) => {
      console.log(
        `[Orchestrator] [TX] Saving risk assessment checkpoint and updating analysis`,
      );

      // Save checkpoint
      await tx.analysisCheckpoint.create({
        data: {
          analysisId: analysis.id,
          phase: "risk_assessment",
          stateSnapshot: JSON.stringify(riskResult.state),
        },
      });

      // Update analysis record with overall risk
      await tx.analysis.update({
        where: { id: analysis.id },
        data: {
          overallRiskScore: riskResult.state.analysis.overallRiskScore,
          overallRiskLevel: riskResult.state.analysis.overallRiskLevel,
        },
      });
    });

    // Run negotiation agent (LLM processing - OUTSIDE transaction)
    console.log(`[Orchestrator] Running negotiation agent`);
    const negotiationResult = await negotiationAgent({
      state: riskResult.state,
    });

    if (!negotiationResult.success) {
      // Mark analysis as failed atomically
      await prisma.$transaction(async (tx) => {
        await tx.analysis.update({
          where: { id: analysis.id },
          data: { status: "failed" },
        });
        await tx.contract.update({
          where: { id: contractId },
          data: { status: "failed" },
        });
      });

      throw new Error(
        `Negotiation analysis failed: ${negotiationResult.error}`,
      );
    }

    // TRANSACTION 5: Save negotiation checkpoint + update analysis atomically
    await prisma.$transaction(async (tx) => {
      console.log(
        `[Orchestrator] [TX] Saving negotiation checkpoint and updating analysis`,
      );

      // Save checkpoint
      await tx.analysisCheckpoint.create({
        data: {
          analysisId: analysis.id,
          phase: "negotiation",
          stateSnapshot: JSON.stringify(negotiationResult.state),
        },
      });

      // Update analysis record with escalation level and themes
      await tx.analysis.update({
        where: { id: analysis.id },
        data: {
          escalationLevel: negotiationResult.state.analysis.escalationLevel,
          mainThemes: negotiationResult.state.analysis.mainThemes,
        },
      });
    });

    // Run summarization agent (LLM processing - OUTSIDE transaction)
    console.log(`[Orchestrator] Running summarization agent`);
    const summarizationResult = await summarizationAgent({
      state: negotiationResult.state,
    });

    if (!summarizationResult.success) {
      // Mark analysis as failed atomically
      await prisma.$transaction(async (tx) => {
        await tx.analysis.update({
          where: { id: analysis.id },
          data: { status: "failed" },
        });
        await tx.contract.update({
          where: { id: contractId },
          data: { status: "failed" },
        });
      });

      throw new Error(`Summarization failed: ${summarizationResult.error}`);
    }

    // TRANSACTION 6: Save final checkpoint + mark as completed atomically
    await prisma.$transaction(async (tx) => {
      console.log(
        `[Orchestrator] [TX] Saving summarization checkpoint and marking as completed`,
      );

      // Save checkpoint
      await tx.analysisCheckpoint.create({
        data: {
          analysisId: analysis.id,
          phase: "summarization",
          stateSnapshot: JSON.stringify(summarizationResult.state),
        },
      });

      // Mark analysis as completed
      await tx.analysis.update({
        where: { id: analysis.id },
        data: {
          status: "completed",
          completedAt: new Date(),
        },
      });

      // Mark contract as completed
      await tx.contract.update({
        where: { id: contractId },
        data: { status: "completed" },
      });
    });

    console.log(
      `[Orchestrator] Analysis ${analysis.id} completed successfully`,
    );

    return {
      analysisId: analysis.id,
      success: true,
    };
  } catch (error) {
    const errorMessage =
      error instanceof Error ? error.message : "Unknown error";
    console.error(`[Orchestrator] Error:`, error);

    return {
      analysisId: "",
      success: false,
      error: errorMessage,
    };
  }
}

/**
 * Build initial ContractReviewState
 */
function buildInitialState(
  contract: {
    id: string;
    title: string;
    gcName: string | null;
    projectName: string | null;
    sourceFileUrl: string;
    fileType: string;
    fileSizeBytes: number;
    createdAt: Date;
    organizationId: string;
  },
  analysisId: string,
  userId: string,
): ContractReviewState {
  const context: ContractReviewContext = {
    analysisId,
    contractId: contract.id,
    organizationId: contract.organizationId,
    userId,
    startedAt: new Date().toISOString(),
    riskProfileLevel: "medium", // Default, could come from org settings
    // jurisdiction and trade could come from contract metadata or org settings
  };

  return {
    context,
    contract: {
      id: contract.id,
      title: contract.title,
      gcName: contract.gcName || undefined,
      projectName: contract.projectName || undefined,
      fileMeta: {
        filename: contract.sourceFileUrl, // Using sourceFileUrl as filename for now
        sourceFileUrl: contract.sourceFileUrl,
        mimeType: contract.fileType,
        sizeBytes: contract.fileSizeBytes,
        uploadedAt: contract.createdAt,
      },
      rawText: "",
      pages: [],
      sections: [],
    },
    clauses: {
      items: [],
      totalCount: 0,
    },
    analysis: {
      overallRiskScore: undefined,
      overallRiskLevel: undefined,
      summaryText: undefined,
      mainThemes: [],
      escalationLevel: undefined,
    },
    recommendations: {
      negotiationPriorities: [],
      acceptableRisks: [],
      redlineItems: [],
    },
    feedback: {
      clauseFeedback: [],
      overallFeedback: [],
    },
    system: {
      currentAgent: "init",
      phaseProgress: {
        parsing: 0,
        typing: 0,
        riskAssessment: 0,
        negotiation: 0,
        qa: 0,
        summarization: 0,
      },
      errors: [],
      logs: [
        {
          timestamp: new Date().toISOString(),
          agent: "init",
          level: "info",
          message: "Analysis started",
        },
      ],
    },
  };
}
