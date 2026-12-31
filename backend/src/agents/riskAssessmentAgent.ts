/**
 * Risk Assessment Agent
 * Assesses risk level of clauses using LLM + rules engine
 *
 * Performance Optimizations:
 * - Parallel processing with concurrency limit (3 simultaneous LLM calls)
 * - Batch database updates
 */

import type { ContractReviewState, ClauseData } from "@subscore/common";
import { riskAssessmentService } from "../services/llm/riskAssessmentService";
import { riskDetector } from "../services/rules/riskDetector";
import { analysisRepository } from "../db/repositories/analysisRepository";
import pLimit from "p-limit";

export interface RiskAssessmentAgentInput {
  state: ContractReviewState;
}

export interface RiskAssessmentAgentOutput {
  state: ContractReviewState;
  success: boolean;
  error?: string;
}

/**
 * Risk Assessment Agent
 * Reads clauses with types, assesses risk using LLM + rules, and updates the database
 */
export async function riskAssessmentAgent(
  input: RiskAssessmentAgentInput,
): Promise<RiskAssessmentAgentOutput> {
  const { state } = input;

  try {
    console.log(
      `[RiskAssessmentAgent] Starting risk assessment for analysis ${state.context.analysisId}`,
    );

    const clauses = state.clauses.items;
    if (clauses.length === 0) {
      console.log(`[RiskAssessmentAgent] No clauses to assess`);
      return {
        state,
        success: true,
      };
    }

    console.log(
      `[RiskAssessmentAgent] Assessing risk for ${clauses.length} clauses...`,
    );

    // Prepare context info for LLM
    const contextInfo = {
      gcName: state.contract.gcName,
      projectName: state.contract.projectName,
      riskProfileLevel: state.context.riskProfileLevel,
    };

    // Check if OPENAI_API_KEY is available
    const hasOpenAI = !!process.env.OPENAI_API_KEY;

    if (!hasOpenAI) {
      console.log(
        `[RiskAssessmentAgent] OPENAI_API_KEY not set, using rules-based assessment only`,
      );
    }

    // Parallel processing with concurrency limit
    const CONCURRENCY_LIMIT = parseInt(
      process.env.RISK_ASSESSMENT_CONCURRENCY || "3",
      10,
    );
    const limit = pLimit(CONCURRENCY_LIMIT);

    console.log(
      `[RiskAssessmentAgent] Processing clauses with concurrency limit: ${CONCURRENCY_LIMIT}`,
    );

    // Create async task for each clause
    const assessmentTasks = clauses.map((clause) =>
      limit(async () => {
        let llmRiskLevel = clause.llmRiskLevel;
        let llmRiskScore = clause.llmRiskScore;
        let llmExplanation = clause.llmExplanation;
        let ruleHits = clause.ruleHits || [];
        let tags = clause.tags || [];
        let adjustedRiskScore = clause.adjustedRiskScore;
        let adjustedRiskLevel = clause.adjustedRiskLevel;

        // Run rules-based detection first (fast, free)
        const rulesResult = riskDetector.detectRisk(
          clause.text,
          clause.clauseType,
          clause.subType,
          clause.heading,
        );

        if (hasOpenAI) {
          // Use LLM for risk assessment
          try {
            const llmResult = await riskAssessmentService.assessClauseRisk(
              clause.text,
              clause.clauseType,
              clause.subType,
              contextInfo,
            );

            llmRiskLevel = llmResult.riskLevel;
            llmRiskScore = llmResult.riskScore;
            llmExplanation = llmResult.explanation;

            // Combine LLM assessment with rules engine
            ruleHits = rulesResult.ruleHits;
            tags = rulesResult.tags;

            // Adjust LLM score based on rules
            adjustedRiskScore = Math.max(
              0,
              Math.min(100, llmRiskScore + rulesResult.riskAdjustment),
            );
            adjustedRiskLevel = scoreToLevel(adjustedRiskScore);

            console.log(
              `[RiskAssessmentAgent] Clause ${clause.index}: LLM=${llmRiskLevel}(${llmRiskScore}), Rules adj=${rulesResult.riskAdjustment}, Final=${adjustedRiskLevel}(${adjustedRiskScore})`,
            );
          } catch (error) {
            console.error(
              `[RiskAssessmentAgent] LLM assessment failed for clause ${clause.index}:`,
              error,
            );

            // Fallback to rules-based assessment
            console.log(
              `[RiskAssessmentAgent] Falling back to rules-based assessment`,
            );
            llmRiskLevel = rulesResult.riskLevel;
            llmRiskScore = rulesResult.riskScore;
            llmExplanation = rulesResult.explanation;
            ruleHits = rulesResult.ruleHits;
            tags = rulesResult.tags;
            adjustedRiskScore = rulesResult.riskScore;
            adjustedRiskLevel = rulesResult.riskLevel;
          }
        } else {
          // No OpenAI key, use rules-based assessment only
          llmRiskLevel = rulesResult.riskLevel;
          llmRiskScore = rulesResult.riskScore;
          llmExplanation = rulesResult.explanation;
          ruleHits = rulesResult.ruleHits;
          tags = rulesResult.tags;
          adjustedRiskScore = rulesResult.riskScore;
          adjustedRiskLevel = rulesResult.riskLevel;

          console.log(
            `[RiskAssessmentAgent] Clause ${clause.index}: Rules-based=${adjustedRiskLevel}(${adjustedRiskScore})`,
          );
        }

        // Return updated clause
        return {
          ...clause,
          llmRiskLevel,
          llmRiskScore,
          llmExplanation,
          ruleHits,
          tags,
          adjustedRiskScore,
          adjustedRiskLevel,
        };
      }),
    );

    // Wait for all assessments to complete (parallel processing)
    console.log(
      `[RiskAssessmentAgent] Waiting for ${assessmentTasks.length} parallel assessments...`,
    );
    const updatedClauses = await Promise.all(assessmentTasks);
    console.log(`[RiskAssessmentAgent] All assessments complete`);

    // Update clauses in database (batch update for better performance)
    console.log(
      `[RiskAssessmentAgent] Batch updating ${updatedClauses.length} clauses in database...`,
    );

    const clauseUpdates = updatedClauses
      .filter((clause) => clause.id && !clause.id.startsWith("temp_")) // Skip invalid IDs
      .map((clause) => ({
        id: clause.id!,
        data: {
          llmRiskLevel: clause.llmRiskLevel,
          llmRiskScore: clause.llmRiskScore,
          llmExplanation: clause.llmExplanation,
          ruleHits: clause.ruleHits,
          tags: clause.tags,
          adjustedRiskScore: clause.adjustedRiskScore,
          adjustedRiskLevel: clause.adjustedRiskLevel,
        },
      }));

    if (clauseUpdates.length > 0) {
      await analysisRepository.updateManyClauses(clauseUpdates);
      console.log(
        `[RiskAssessmentAgent] Batch update complete: ${clauseUpdates.length} clauses updated`,
      );
    }

    // Calculate overall risk score
    const overallRiskScore = calculateOverallRiskScore(updatedClauses);
    const overallRiskLevel = scoreToLevel(overallRiskScore);

    console.log(
      `[RiskAssessmentAgent] Overall risk: ${overallRiskLevel} (${overallRiskScore})`,
    );

    // Update state with risk-assessed clauses
    const updatedState: ContractReviewState = {
      ...state,
      clauses: {
        items: updatedClauses,
        totalCount: updatedClauses.length,
      },
      analysis: {
        ...state.analysis,
        overallRiskScore,
        overallRiskLevel,
      },
      system: {
        ...state.system,
        currentAgent: "risk_assessment",
        phaseProgress:
          typeof state.system.phaseProgress === "object"
            ? { ...state.system.phaseProgress, riskAssessment: 100 }
            : {
                parsing: 100,
                typing: 100,
                riskAssessment: 100,
                negotiation: 0,
                qa: 0,
                summarization: 0,
              },
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "risk_assessment",
            level: "info",
            message: `Assessed risk for ${updatedClauses.length} clauses. Overall risk: ${overallRiskLevel}`,
          },
        ],
      },
    };

    console.log(`[RiskAssessmentAgent] Risk assessment complete`);

    return {
      state: updatedState,
      success: true,
    };
  } catch (error) {
    const errorMessage =
      error instanceof Error ? error.message : "Unknown risk assessment error";
    console.error(`[RiskAssessmentAgent] Error:`, error);

    // Update state with error
    const errorState: ContractReviewState = {
      ...state,
      system: {
        ...state.system,
        currentAgent: "risk_assessment",
        errors: [
          ...(state.system.errors || []),
          {
            agent: "risk_assessment",
            message: errorMessage,
            timestamp: new Date().toISOString(),
          },
        ],
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "risk_assessment",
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

/**
 * Convert risk score to risk level
 */
function scoreToLevel(score: number): "low" | "medium" | "high" {
  if (score >= 70) return "high";
  if (score >= 40) return "medium";
  return "low";
}

/**
 * Calculate overall risk score from clause risk scores
 * Uses weighted average with emphasis on high-risk clauses
 */
function calculateOverallRiskScore(clauses: ClauseData[]): number {
  if (clauses.length === 0) return 50; // Default medium

  const clausesWithRisk = clauses.filter(
    (c) => c.adjustedRiskScore !== undefined,
  );
  if (clausesWithRisk.length === 0) return 50;

  // Calculate weighted average
  // High-risk clauses (70+) get 2x weight
  // Medium clauses (40-69) get 1x weight
  // Low clauses (<40) get 0.5x weight
  let totalWeightedScore = 0;
  let totalWeight = 0;

  for (const clause of clausesWithRisk) {
    const score = clause.adjustedRiskScore!;
    let weight = 1;

    if (score >= 70) {
      weight = 2; // High risk clauses are more important
    } else if (score < 40) {
      weight = 0.5; // Low risk clauses are less important
    }

    totalWeightedScore += score * weight;
    totalWeight += weight;
  }

  const weightedAverage = Math.round(totalWeightedScore / totalWeight);

  // Clamp to 0-100
  return Math.max(0, Math.min(100, weightedAverage));
}
