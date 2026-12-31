/**
 * Clause Typing Agent
 * Classifies clauses into legal types using LLM + rules engine
 */

import type { ContractReviewState, ClauseData } from "@subscore/common";
import { clauseClassificationService } from "../services/llm/clauseClassificationService";
import { clauseTypeDetector } from "../services/rules/clauseTypeDetector";
import { analysisRepository } from "../db/repositories/analysisRepository";

export interface ClauseTypingAgentInput {
  state: ContractReviewState;
}

export interface ClauseTypingAgentOutput {
  state: ContractReviewState;
  success: boolean;
  error?: string;
}

/**
 * Clause Typing Agent
 * Reads clauses, classifies them using LLM + rules, and updates the database
 */
export async function clauseTypingAgent(
  input: ClauseTypingAgentInput,
): Promise<ClauseTypingAgentOutput> {
  const { state } = input;

  try {
    console.log(
      `[ClauseTypingAgent] Starting clause typing for analysis ${state.context.analysisId}`,
    );

    const clauses = state.clauses.items;
    if (clauses.length === 0) {
      console.log(`[ClauseTypingAgent] No clauses to classify`);
      return {
        state,
        success: true,
      };
    }

    console.log(`[ClauseTypingAgent] Classifying ${clauses.length} clauses...`);

    // Prepare context info for LLM
    const contextInfo = {
      gcName: state.contract.gcName,
      projectName: state.contract.projectName,
    };

    // Check if OPENAI_API_KEY is available
    const hasOpenAI = !!process.env.OPENAI_API_KEY;

    if (!hasOpenAI) {
      console.log(
        `[ClauseTypingAgent] OPENAI_API_KEY not set, using rules-based classification only`,
      );
    }

    // Classify clauses using BATCH processing (5x faster!)
    const updatedClauses: ClauseData[] = [];
    const BATCH_SIZE = 5;

    if (hasOpenAI) {
      // Process clauses in batches of 5 for optimal performance
      for (let i = 0; i < clauses.length; i += BATCH_SIZE) {
        const batch = clauses.slice(i, i + BATCH_SIZE);
        console.log(
          `[ClauseTypingAgent] Processing batch ${Math.floor(i / BATCH_SIZE) + 1}/${Math.ceil(clauses.length / BATCH_SIZE)} (${batch.length} clauses)...`,
        );

        try {
          // Batch classify using SINGLE API call
          const batchInput = batch.map((clause) => ({
            text: clause.text,
            heading: clause.heading,
            index: clause.index,
          }));

          const llmResults =
            await clauseClassificationService.classifyClausesBatch(
              batchInput,
              contextInfo,
            );

          // Process batch results
          for (let j = 0; j < batch.length; j++) {
            const clause = batch[j];
            const llmResult = llmResults[j];

            let clauseType = llmResult?.clauseType || "other";
            let subType = llmResult?.subType;

            // Try rules-based hint for fallback
            const rulesHint = clauseTypeDetector.detectClauseType(
              clause.text,
              clause.heading,
            );

            // If LLM returns "other" but rules found something, use rules result
            if (
              clauseType === "other" &&
              rulesHint &&
              rulesHint.confidence > 0.5
            ) {
              console.log(
                `[ClauseTypingAgent] Clause ${clause.index}: LLM returned "other", using rules result: ${rulesHint.clauseType}`,
              );
              clauseType = rulesHint.clauseType;
              subType = rulesHint.subType;
            }

            updatedClauses.push({
              ...clause,
              clauseType,
              subType,
            });

            console.log(
              `[ClauseTypingAgent] Clause ${clause.index}: ${clauseType}${subType ? ` (${subType})` : ""}`,
            );
          }
        } catch (error) {
          console.error(
            `[ClauseTypingAgent] Batch classification failed for batch starting at ${i}:`,
            error,
          );

          // Fallback: Process this batch with rules only
          for (const clause of batch) {
            const rulesHint = clauseTypeDetector.detectClauseType(
              clause.text,
              clause.heading,
            );

            const clauseType = rulesHint?.clauseType || "other";
            const subType = rulesHint?.subType;

            updatedClauses.push({
              ...clause,
              clauseType,
              subType,
            });

            console.log(
              `[ClauseTypingAgent] Clause ${clause.index} (fallback): ${clauseType}${subType ? ` (${subType})` : ""}`,
            );
          }
        }
      }
    } else {
      // No OpenAI key, use rules-based only
      for (const clause of clauses) {
        const rulesHint = clauseTypeDetector.detectClauseType(
          clause.text,
          clause.heading,
        );

        const clauseType = rulesHint?.clauseType || "other";
        const subType = rulesHint?.subType;

        updatedClauses.push({
          ...clause,
          clauseType,
          subType,
        });

        console.log(
          `[ClauseTypingAgent] Clause ${clause.index} (rules-only): ${clauseType}${subType ? ` (${subType})` : ""}`,
        );
      }
    }

    // Update clauses in database
    console.log(`[ClauseTypingAgent] Updating clauses in database...`);

    for (const clause of updatedClauses) {
      // Skip clauses without IDs or with temporary IDs
      if (!clause.id || clause.id.startsWith("temp_")) {
        continue;
      }

      await analysisRepository.updateClause(clause.id, {
        clauseType: clause.clauseType,
        subType: clause.subType,
      });
    }

    // Update state with typed clauses
    const updatedState: ContractReviewState = {
      ...state,
      clauses: {
        items: updatedClauses,
        totalCount: updatedClauses.length,
      },
      system: {
        ...state.system,
        currentAgent: "clause_typing",
        phaseProgress:
          typeof state.system.phaseProgress === "object"
            ? { ...state.system.phaseProgress, typing: 100 }
            : {
                parsing: 100,
                typing: 100,
                riskAssessment: 0,
                negotiation: 0,
                qa: 0,
                summarization: 0,
              },
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "clause_typing",
            level: "info",
            message: `Classified ${updatedClauses.length} clauses`,
          },
        ],
      },
    };

    console.log(`[ClauseTypingAgent] Clause typing complete`);

    return {
      state: updatedState,
      success: true,
    };
  } catch (error) {
    const errorMessage =
      error instanceof Error ? error.message : "Unknown clause typing error";
    console.error(`[ClauseTypingAgent] Error:`, error);

    // Update state with error
    const errorState: ContractReviewState = {
      ...state,
      system: {
        ...state.system,
        currentAgent: "clause_typing",
        errors: [
          ...(state.system.errors || []),
          {
            agent: "clause_typing",
            message: errorMessage,
            timestamp: new Date().toISOString(),
          },
        ],
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "clause_typing",
            level: "error",
            message: errorMessage,
          },
        ],
      },
    };

    return {
      state: errorState,
      success: false,
      error: errorMessage,
    };
  }
}
