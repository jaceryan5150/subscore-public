/**
 * Negotiation Agent
 * Generates negotiation recommendations for high-risk clauses
 */

import type { ContractReviewState, ClauseData } from "@subscore/common";
import { negotiationRecommendationService } from "../services/llm/negotiationRecommendationService";
import { negotiationPrioritizer, type NegotiationPriority } from "../services/rules/negotiationPrioritizer";
import { analysisRepository } from "../db/repositories/analysisRepository";

export interface NegotiationAgentInput {
  state: ContractReviewState;
}

export interface NegotiationAgentOutput {
  state: ContractReviewState;
  success: boolean;
  error?: string;
}

/**
 * Negotiation Agent
 * Analyzes risk-assessed clauses and generates actionable negotiation recommendations
 */
export async function negotiationAgent(input: NegotiationAgentInput): Promise<NegotiationAgentOutput> {
  const { state } = input;

  try {
    console.log(`[NegotiationAgent] Starting negotiation analysis for analysis ${state.context.analysisId}`);

    const clauses = state.clauses.items;
    if (clauses.length === 0) {
      console.log(`[NegotiationAgent] No clauses to analyze`);
      return {
        state,
        success: true,
      };
    }

    console.log(`[NegotiationAgent] Analyzing ${clauses.length} clauses for negotiation priorities...`);

    // Prepare context info
    const contextInfo = {
      gcName: state.contract.gcName,
      projectName: state.contract.projectName,
      riskProfileLevel: state.context.riskProfileLevel,
    };

    // Check if OPENAI_API_KEY is available
    const hasOpenAI = !!process.env.OPENAI_API_KEY;

    if (!hasOpenAI) {
      console.log(`[NegotiationAgent] OPENAI_API_KEY not set, using rules-based recommendations only`);
    }

    // Analyze each clause for negotiation priority
    const clausesWithPriorities: Array<ClauseData & { priority?: NegotiationPriority; priorityScore?: number; isCritical?: boolean }> = [];

    for (const clause of clauses) {
      // Prioritize clause using rules
      const prioritization = negotiationPrioritizer.prioritize(
        clause.adjustedRiskLevel || clause.llmRiskLevel,
        clause.adjustedRiskScore || clause.llmRiskScore,
        clause.clauseType,
        clause.subType,
        clause.ruleHits,
        clause.tags
      );

      console.log(
        `[NegotiationAgent] Clause ${clause.index}: ${prioritization.priority} (score: ${prioritization.priorityScore}${prioritization.isCritical ? ", CRITICAL" : ""})`
      );

      // Only generate recommendations for clauses that need negotiation
      let suggestedRevision = clause.suggestedRevision;
      let negotiationPoints = clause.negotiationPoints;

      // NEW: Two-tier surgical edits
      let safeEditText = null;
      let safeEditRationale = null;
      let safeEditConfidence = null;
      let stretchEditText = null;
      let stretchEditRationale = null;
      let stretchEditConfidence = null;
      let changedPhrases: string[] = [];
      let editStrategy = null;

      // NEW: Surgical edit criteria - only for HIGH risk + must/should negotiate
      const needsSurgicalEdits =
        (clause.adjustedRiskLevel === "high" || (clause.adjustedRiskScore || 0) >= 70) &&
        (prioritization.priority === "must_negotiate" || prioritization.priority === "should_negotiate");

      if (
        prioritization.priority === "must_negotiate" ||
        prioritization.priority === "should_negotiate" ||
        (prioritization.priority === "acceptable_with_conditions" && hasOpenAI)
      ) {
        if (hasOpenAI) {
          // Generate LLM recommendations
          try {
            const recommendation = await negotiationRecommendationService.generateRecommendations(
              clause.text,
              clause.clauseType,
              clause.subType,
              clause.adjustedRiskLevel || clause.llmRiskLevel,
              clause.adjustedRiskScore || clause.llmRiskScore,
              clause.llmExplanation,
              contextInfo
            );

            suggestedRevision = recommendation.suggestedRevision;
            negotiationPoints = JSON.stringify({
              strategy: recommendation.strategy,
              points: recommendation.negotiationPoints,
              fallback: recommendation.fallbackPosition,
            });

            // NEW: Extract surgical edits if generated
            if (needsSurgicalEdits && recommendation.safeEdit) {
              safeEditText = recommendation.safeEdit.text;
              safeEditRationale = recommendation.safeEdit.rationale;
              safeEditConfidence = recommendation.safeEdit.confidence;
            }

            if (needsSurgicalEdits && recommendation.stretchEdit) {
              stretchEditText = recommendation.stretchEdit.text;
              stretchEditRationale = recommendation.stretchEdit.rationale;
              stretchEditConfidence = recommendation.stretchEdit.confidence;
            }

            editStrategy = recommendation.editStrategy;

            // Extract changed phrases for easy reference
            if (recommendation.safeEdit?.changedPhrases) {
              changedPhrases = recommendation.safeEdit.changedPhrases.map(cp => cp.original);
            }

            console.log(
              `[NegotiationAgent] Generated LLM recommendations for clause ${clause.index}: ${recommendation.negotiationPoints.length} points, Safe=${!!safeEditText}, Stretch=${!!stretchEditText}`
            );
          } catch (error) {
            console.error(`[NegotiationAgent] LLM recommendation failed for clause ${clause.index}:`, error);

            // Fallback to rules-based recommendations
            negotiationPoints = JSON.stringify({
              strategy: `Address this ${prioritization.priority.replace("_", " ")} clause.`,
              points: prioritization.reasons,
              fallback: undefined,
            });
          }
        } else {
          // No OpenAI, use rules-based recommendations
          negotiationPoints = JSON.stringify({
            strategy: `Address this ${prioritization.priority.replace("_", " ")} clause.`,
            points: prioritization.reasons,
            fallback: undefined,
          });
        }
      }

      clausesWithPriorities.push({
        ...clause,
        suggestedRevision,
        negotiationPoints,
        // NEW: Two-tier surgical edits
        safeEditText,
        safeEditRationale,
        safeEditConfidence,
        stretchEditText,
        stretchEditRationale,
        stretchEditConfidence,
        changedPhrases,
        editStrategy,
        priority: prioritization.priority,
        priorityScore: prioritization.priorityScore,
        isCritical: prioritization.isCritical,
      });
    }

    // Update clauses in database
    console.log(`[NegotiationAgent] Updating clauses in database...`);

    for (const clause of clausesWithPriorities) {
      // Skip clauses without IDs or with temporary IDs
      if (!clause.id || clause.id.startsWith("temp_")) {
        continue;
      }

      await analysisRepository.updateClause(clause.id, {
        suggestedRevision: clause.suggestedRevision,
        negotiationPoints: clause.negotiationPoints,
        // NEW: Two-tier surgical edits
        safeEditText: clause.safeEditText,
        safeEditRationale: clause.safeEditRationale,
        safeEditConfidence: clause.safeEditConfidence,
        stretchEditText: clause.stretchEditText,
        stretchEditRationale: clause.stretchEditRationale,
        stretchEditConfidence: clause.stretchEditConfidence,
        changedPhrases: clause.changedPhrases,
        editStrategy: clause.editStrategy,
      });
    }

    // Calculate escalation level
    const { escalationLevel, reason } = negotiationPrioritizer.calculateEscalationLevel(clausesWithPriorities);

    console.log(`[NegotiationAgent] Escalation level: ${escalationLevel}`);
    console.log(`[NegotiationAgent] Reason: ${reason}`);

    // Count priorities for summary
    const priorityCounts = {
      must_negotiate: clausesWithPriorities.filter((c) => c.priority === "must_negotiate").length,
      should_negotiate: clausesWithPriorities.filter((c) => c.priority === "should_negotiate").length,
      acceptable_with_conditions: clausesWithPriorities.filter((c) => c.priority === "acceptable_with_conditions")
        .length,
      acceptable: clausesWithPriorities.filter((c) => c.priority === "acceptable").length,
    };

    // Build main themes
    const mainThemes: string[] = [];
    if (priorityCounts.must_negotiate > 0) {
      mainThemes.push(`${priorityCounts.must_negotiate} critical clauses requiring negotiation`);
    }
    if (priorityCounts.should_negotiate > 0) {
      mainThemes.push(`${priorityCounts.should_negotiate} clauses recommended for negotiation`);
    }

    // Identify specific high-priority clause types
    const criticalTypes = new Set(
      clausesWithPriorities
        .filter((c) => c.isCritical && c.clauseType)
        .map((c) => c.clauseType)
    );
    for (const type of criticalTypes) {
      mainThemes.push(`Critical ${type} clause`);
    }

    // Update state with negotiation recommendations
    const updatedState: ContractReviewState = {
      ...state,
      clauses: {
        items: clausesWithPriorities,
        totalCount: clausesWithPriorities.length,
      },
      analysis: {
        ...state.analysis,
        mainThemes: [...(state.analysis.mainThemes || []), ...mainThemes],
        escalationLevel,
      },
      recommendations: {
        ...state.recommendations,
        negotiationPriorities: clausesWithPriorities
          .filter((c) => c.priority === "must_negotiate" || c.priority === "should_negotiate")
          .map((c) => c.id || `clause-${c.index}`),
        acceptableRisks: clausesWithPriorities
          .filter((c) => c.priority === "acceptable" || c.priority === "acceptable_with_conditions")
          .map((c) => c.id || `clause-${c.index}`),
        redlineItems: clausesWithPriorities
          .filter((c) => c.suggestedRevision)
          .map((c) => c.id || `clause-${c.index}`),
      },
      system: {
        ...state.system,
        currentAgent: "negotiation",
        phaseProgress: typeof state.system.phaseProgress === "object"
          ? { ...state.system.phaseProgress, negotiation: 100 }
          : { parsing: 100, typing: 100, riskAssessment: 100, negotiation: 100, qa: 0, summarization: 0 },
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "negotiation",
            level: "info",
            message: `Generated negotiation recommendations. Escalation: ${escalationLevel}. Must negotiate: ${priorityCounts.must_negotiate}, Should negotiate: ${priorityCounts.should_negotiate}`,
          },
        ],
      },
    };

    console.log(`[NegotiationAgent] Negotiation analysis complete`);

    return {
      state: updatedState,
      success: true,
    };
  } catch (error) {
    const errorMessage = error instanceof Error ? error.message : "Unknown negotiation error";
    console.error(`[NegotiationAgent] Error:`, error);

    // Update state with error
    const errorState: ContractReviewState = {
      ...state,
      system: {
        ...state.system,
        currentAgent: "negotiation",
        errors: [
          ...(state.system.errors || []),
          {
            agent: "negotiation",
            message: errorMessage,
            timestamp: new Date().toISOString(),
          },
        ],
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "negotiation",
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
