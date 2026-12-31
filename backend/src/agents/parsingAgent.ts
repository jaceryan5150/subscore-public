/**
 * Parsing Agent
 * Extracts text, sections, and initial clauses from contract files
 */

import type { ContractReviewState, ClauseData } from "@subscore/common";
import { storageService } from "../services/storage";
import { parsingService } from "../services/parsing/parsingService";

export interface ParsingAgentInput {
  state: ContractReviewState;
}

export interface ParsingAgentOutput {
  state: ContractReviewState;
  success: boolean;
  error?: string;
}

/**
 * Parsing Agent
 * Loads contract file, extracts text and structure, creates initial clauses
 */
export async function parsingAgent(input: ParsingAgentInput): Promise<ParsingAgentOutput> {
  const { state } = input;

  try {
    console.log(`[ParsingAgent] Starting parsing for contract ${state.contract.id || state.context.contractId}`);

    // Load contract file from storage
    if (!state.contract.fileMeta.sourceFileUrl) {
      throw new Error("No source file URL found");
    }
    const fileBuffer = await storageService.downloadFile(
      state.contract.fileMeta.sourceFileUrl
    );

    console.log(`[ParsingAgent] Loaded file, size: ${fileBuffer.length} bytes`);

    // Parse the document
    const parsed = await parsingService.parseFile(
      fileBuffer,
      state.contract.fileMeta.mimeType
    );

    console.log(`[ParsingAgent] Parsed document: ${parsed.metadata.pageCount} pages, ${parsed.metadata.characterCount} chars`);

    // Split into clauses
    const clauseSegments = parsingService.splitIntoClauses(parsed.rawText);

    console.log(`[ParsingAgent] Extracted ${clauseSegments.length} clause segments`);

    // Convert to ClauseData format
    const clauses: ClauseData[] = clauseSegments.map((segment) => ({
      id: `temp_${segment.index}`, // Temporary ID, will be replaced by DB
      index: segment.index,
      text: segment.text,
      heading: undefined,
      pageStart: undefined,
      pageEnd: undefined,
      sectionId: undefined,
      // Classification (will be filled by clause typing agent)
      clauseType: undefined,
      subType: undefined,
      // Risk assessment (will be filled by risk assessment agent)
      llmRiskLevel: undefined,
      llmRiskScore: undefined,
      llmExplanation: undefined,
      // Rules engine (will be filled by risk assessment agent)
      ruleHits: [],
      tags: [],
      adjustedRiskScore: undefined,
      adjustedRiskLevel: undefined,
      // Negotiation (will be filled by negotiation agent)
      suggestedRevision: undefined,
      negotiationPoints: undefined,
      // QA (will be filled by QA agent)
      qaFlags: [],
    }));

    // Update state with parsed data
    const updatedState: ContractReviewState = {
      ...state,
      contract: {
        ...state.contract,
        rawText: parsed.rawText,
        pages: parsed.pages.map((p) => ({
          number: p.pageNumber,
          text: p.text,
        })),
        sections: parsed.sections.map((s) => ({
          heading: s.heading,
          text: s.text,
          startIndex: s.startIndex,
          endIndex: s.endIndex,
        })),
      },
      clauses: {
        items: clauses,
        totalCount: clauses.length,
      },
      system: {
        ...state.system,
        currentAgent: "parsing",
        phaseProgress: {
          parsing: 100,
          typing: 0,
          riskAssessment: 0,
          negotiation: 0,
          qa: 0,
          summarization: 0,
        },
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "parsing",
            level: "info",
            message: `Parsed ${clauses.length} clauses from ${parsed.metadata.pageCount} pages`,
          },
        ],
      },
    };

    console.log(`[ParsingAgent] Parsing complete, created ${clauses.length} clauses`);

    return {
      state: updatedState,
      success: true,
    };
  } catch (error) {
    const errorMessage = error instanceof Error ? error.message : "Unknown parsing error";
    console.error(`[ParsingAgent] Error:`, error);

    // Update state with error
    const errorState: ContractReviewState = {
      ...state,
      system: {
        ...state.system,
        currentAgent: "parsing",
        errors: [
          ...(state.system.errors || []),
          {
            agent: "parsing",
            message: errorMessage,
            timestamp: new Date().toISOString(),
          },
        ],
        logs: [
          ...(state.system.logs || []),
          {
            timestamp: new Date().toISOString(),
            agent: "parsing",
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
