/**
 * Summarization Agent
 * Generates executive summary of contract analysis
 */

import type { ContractReviewState } from "@subscore/common";
import { summarizationService } from "../services/llm/summarizationService";
import { analysisRepository } from "../db/repositories/analysisRepository";

export interface SummarizationAgentInput {
  state: ContractReviewState;
}

export interface SummarizationAgentOutput {
  state: ContractReviewState;
  success: boolean;
  error?: string;
}

/**
 * Summarization Agent
 * Creates executive summary from completed analysis (risk + negotiation)
 */
export async function summarizationAgent(input: SummarizationAgentInput): Promise<SummarizationAgentOutput> {
  const { state } = input;

  try {
    console.log(`[SummarizationAgent] Starting summarization for analysis ${state.context.analysisId}`);

    const clauses = state.clauses.items;
    if (clauses.length === 0) {
      console.log(`[SummarizationAgent] No clauses to summarize`);
      return {
        state,
        success: true,
      };
    }

    console.log(`[SummarizationAgent] Generating executive summary for ${clauses.length} clauses...`);

    // Check if OPENAI_API_KEY is available
    const hasOpenAI = !!process.env.OPENAI_API_KEY;

    if (!hasOpenAI) {
      console.log(`[SummarizationAgent] OPENAI_API_KEY not set, using template-based summary`);
    }

    // Prepare input for summarization service
    const summarizationInput = {
      contractTitle: state.contract.title || "Untitled Contract",
      gcName: state.contract.gcName || "",
      projectName: state.contract.projectName || "",
      overallRiskLevel: state.analysis.overallRiskLevel,
      overallRiskScore: state.analysis.overallRiskScore,
      escalationLevel: state.analysis.escalationLevel,
      mainThemes: state.analysis.mainThemes,
      clauses,
      clauseCount: clauses.length,
    };

    // Generate summary
    const result = await summarizationService.generateSummary(summarizationInput);

    console.log(`[SummarizationAgent] Generated summary: ${result.summaryText.length} characters`);
    console.log(`[SummarizationAgent] Key findings: ${result.keyFindings.length}`);
    console.log(`[SummarizationAgent] Recommendations: ${result.recommendations.length}`);

    // Update analysis record in database
    if (state.context.analysisId) {
      await analysisRepository.update(state.context.analysisId, {
        summaryText: result.summaryText,
      });
    }

    console.log(`[SummarizationAgent] Updated analysis record with summary`);

    // Update state with summary
    const updatedState: ContractReviewState = {
      ...state,
      analysis: {
        ...state.analysis,
        summaryText: result.summaryText,
      },
      system: {
        ...state.system,
        currentAgent: "summarization",
        phaseProgress: typeof state.system.phaseProgress === "object"
          ? { ...state.system.phaseProgress, summarization: 100 }
          : { parsing: 100, typing: 100, riskAssessment: 100, negotiation: 100, qa: 100, summarization: 100 },
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "summarization",
            level: "info",
            message: `Generated executive summary (${result.summaryText.length} chars, ${result.keyFindings.length} findings, ${result.recommendations.length} recommendations)`,
          },
        ],
      },
    };

    console.log(`[SummarizationAgent] Summarization complete`);

    return {
      state: updatedState,
      success: true,
    };
  } catch (error) {
    const errorMessage = error instanceof Error ? error.message : "Unknown summarization error";
    console.error(`[SummarizationAgent] Error:`, error);

    // Update state with error
    const errorState: ContractReviewState = {
      ...state,
      system: {
        ...state.system,
        currentAgent: "summarization",
        errors: [
          ...(state.system.errors || []),
          {
            agent: "summarization",
            message: errorMessage,
            timestamp: new Date().toISOString(),
          },
        ],
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "summarization",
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
