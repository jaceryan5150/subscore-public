/**
 * Clause Classification Service
 * Uses AI Gateway to classify contract clauses into legal types
 * Enhanced with Accord Project-inspired structured parameter extraction
 */

import type { ClauseType } from "@subscore/common";
import type {
  ClauseParameters,
  IndemnityParameters,
  PaymentParameters,
  LiquidatedDamagesParameters,
  ScheduleParameters,
  TerminationParameters,
  InsuranceParameters,
  WarrantyParameters,
  ChangeOrderParameters,
  DisputeResolutionParameters,
  SafetyParameters,
  ConfidentialityParameters,
  ScopeOfWorkParameters,
} from "@subscore/common";
import { aiGateway, costTracker } from "../ai";

export interface ClauseClassificationResult {
  clauseType: ClauseType;
  subType?: string;
  confidence?: number;
  reasoning?: string;
  extractedParameters?: ClauseParameters;
  parameterConfidence?: number;
}

interface ClassificationContext {
  gcName?: string;
  projectName?: string;
  organizationId?: string;
  analysisId?: string;
}

export class ClauseClassificationService {

  /**
   * Classify a clause and extract structured parameters
   */
  async classifyClause(
    clauseText: string,
    heading?: string,
    contextInfo?: ClassificationContext,
  ): Promise<ClauseClassificationResult> {
    try {
      const systemPrompt = this.buildSystemPrompt();
      const userPrompt = this.buildUserPrompt(clauseText, heading, contextInfo);

      console.log(
        `[Classification] Classifying clause with parameter extraction (${clauseText.length} chars)...`,
      );

      const response = await aiGateway.execute<{
        clauseType: string;
        subType?: string;
        confidence?: number;
        reasoning?: string;
        parameters?: Record<string, unknown>;
        parameterConfidence?: number;
      }>({
        task: {
          type: "classification",
          complexity: "low",
          organizationId: contextInfo?.organizationId,
          analysisId: contextInfo?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "json",
        // Cache classifications for 7 days (stable results for same clause text)
        cacheTtlSeconds: 7 * 24 * 60 * 60,
      });

      const parsed = response.data;

      // Validate clauseType
      const validTypes: ClauseType[] = [
        "indemnity",
        "payment",
        "scope_of_work",
        "schedule",
        "liquidated_damages",
        "termination",
        "dispute_resolution",
        "insurance",
        "warranty",
        "change_orders",
        "safety",
        "confidentiality",
        "other",
      ];

      const clauseType = parsed.clauseType as ClauseType;
      if (!validTypes.includes(clauseType)) {
        console.warn(
          `[LLM] Invalid clauseType "${clauseType}", defaulting to "other"`,
        );
        return {
          clauseType: "other",
          subType: parsed.subType,
          confidence: parsed.confidence,
          reasoning: parsed.reasoning,
        };
      }

      // Build extracted parameters based on clause type
      const extractedParameters = this.buildExtractedParameters(
        clauseType,
        parsed.parameters,
      );

      console.log(
        `[LLM] Classified as: ${clauseType}${parsed.subType ? ` (${parsed.subType})` : ""}` +
        ` with ${Object.keys(parsed.parameters || {}).length} extracted parameters`,
      );

      return {
        clauseType,
        subType: parsed.subType,
        confidence: parsed.confidence,
        reasoning: parsed.reasoning,
        extractedParameters,
        parameterConfidence: parsed.parameterConfidence,
      };
    } catch (error) {
      console.error("[LLM] Classification error:", error);

      // Fallback to "other" on error
      return {
        clauseType: "other",
        subType: undefined,
        confidence: 0,
        reasoning: `Classification failed: ${error instanceof Error ? error.message : "Unknown error"}`,
      };
    }
  }

  /**
   * Build typed ClauseParameters from raw LLM output
   */
  private buildExtractedParameters(
    clauseType: ClauseType,
    rawParams: Record<string, unknown> | undefined,
  ): ClauseParameters | undefined {
    if (!rawParams || Object.keys(rawParams).length === 0) {
      return undefined;
    }

    // Cast through unknown since LLM output is dynamic
    switch (clauseType) {
      case "indemnity":
        return {
          type: "indemnity",
          data: rawParams as unknown as IndemnityParameters,
        };
      case "payment":
        return {
          type: "payment",
          data: rawParams as unknown as PaymentParameters,
        };
      case "liquidated_damages":
        return {
          type: "liquidated_damages",
          data: rawParams as unknown as LiquidatedDamagesParameters,
        };
      case "schedule":
        return {
          type: "schedule",
          data: rawParams as unknown as ScheduleParameters,
        };
      case "termination":
        return {
          type: "termination",
          data: rawParams as unknown as TerminationParameters,
        };
      case "insurance":
        return {
          type: "insurance",
          data: rawParams as unknown as InsuranceParameters,
        };
      case "warranty":
        return {
          type: "warranty",
          data: rawParams as unknown as WarrantyParameters,
        };
      case "change_orders":
        return {
          type: "change_orders",
          data: rawParams as unknown as ChangeOrderParameters,
        };
      case "dispute_resolution":
        return {
          type: "dispute_resolution",
          data: rawParams as unknown as DisputeResolutionParameters,
        };
      case "safety":
        return {
          type: "safety",
          data: rawParams as unknown as SafetyParameters,
        };
      case "confidentiality":
        return {
          type: "confidentiality",
          data: rawParams as unknown as ConfidentialityParameters,
        };
      case "scope_of_work":
        return {
          type: "scope_of_work",
          data: rawParams as unknown as ScopeOfWorkParameters,
        };
      default:
        return { type: "other", data: rawParams };
    }
  }

  /**
   * Build system prompt for clause classification with parameter extraction
   */
  private buildSystemPrompt(): string {
    return `You are a legal contract analyst specializing in construction subcontract agreements. Your task is to:
1. Classify contract clauses into specific legal types
2. Extract structured parameters from the clause text

**Clause Types:**
- indemnity: Clauses about protecting one party from liability or claims
- payment: Payment terms, schedules, progress payments, retainage
- scope_of_work: Description of work to be performed, deliverables, specifications
- schedule: Timeline, milestones, completion dates, delays
- liquidated_damages: Predetermined damages for delays or breaches
- termination: Conditions and procedures for ending the contract
- dispute_resolution: Mediation, arbitration, litigation procedures
- insurance: Insurance requirements, coverage amounts, certificates
- warranty: Quality guarantees, defect correction, warranty periods
- change_orders: Process for contract modifications, change requests
- safety: Safety requirements, OSHA compliance, site conditions
- confidentiality: Non-disclosure, proprietary information protection
- other: Clauses that don't fit the above categories

**Parameter Extraction by Clause Type:**

For INDEMNITY clauses, extract:
- indemnityScope: "broad" | "intermediate" | "limited" | "mutual"
- coversNegligence: boolean (covers indemnitee's own negligence?)
- coversSoleNegligence: boolean (covers indemnitee's SOLE negligence?)
- hasCap: boolean
- capAmount: { value: number, currency: "USD" } if mentioned
- capPercentage: { value: number } if % of contract
- excludesForceMajeure: boolean
- requiresDefense: boolean

For PAYMENT clauses, extract:
- paymentType: "lump_sum" | "unit_price" | "cost_plus" | "time_and_materials"
- payIfPaid: boolean
- payWhenPaid: boolean
- paymentTermDays: number (days after invoice)
- hasRetainage: boolean
- retainagePercentage: { value: number }
- hasProgressPayments: boolean
- latePaymentInterestRate: { value: number } (per annum %)

For LIQUIDATED_DAMAGES clauses, extract:
- rateType: "daily" | "weekly" | "monthly" | "milestone"
- dailyRate: { value: number, currency: "USD" }
- hasCap: boolean
- capAmount: { value: number, currency: "USD" }
- capPercentage: { value: number }
- capDays: number
- excludesForceMajeure: boolean
- excludesOwnerCausedDelays: boolean
- hasEarlyCompletionBonus: boolean

For SCHEDULE clauses, extract:
- timeIsOfEssence: boolean
- contractDuration: { value: number, unit: "days" | "weeks" | "months" }
- floatOwnership: "contractor" | "owner" | "shared" | "project"
- hasMilestones: boolean
- delayNoticeRequired: boolean
- delayNoticePeriod: { value: number, unit: "days" }

For TERMINATION clauses, extract:
- terminationForConvenience: boolean
- terminationForCause: boolean
- convenienceNoticePeriod: { value: number, unit: "days" }
- causeNoticePeriod: { value: number, unit: "days" }
- curePeriod: { value: number, unit: "days" }
- subcontractorCanTerminate: boolean

For INSURANCE clauses, extract:
- glRequired: boolean
- glPerOccurrence: { value: number, currency: "USD" }
- glAggregate: { value: number, currency: "USD" }
- wcRequired: boolean
- autoRequired: boolean
- umbrellaRequired: boolean
- umbrellaLimit: { value: number, currency: "USD" }
- additionalInsuredRequired: boolean
- waiverOfSubrogation: boolean

For WARRANTY clauses, extract:
- warrantyPeriod: { value: number, unit: "months" | "years" }
- warrantyStartTrigger: "substantial_completion" | "final_completion"
- defectCorrectionPeriod: { value: number, unit: "days" }

For CHANGE_ORDERS clauses, extract:
- writtenChangeOrderRequired: boolean
- markupAllowed: boolean
- overheadPercentage: { value: number }
- profitPercentage: { value: number }
- timeExtensionForChanges: boolean

For DISPUTE_RESOLUTION clauses, extract:
- primaryMethod: "litigation" | "arbitration" | "mediation"
- hasMultiStepProcess: boolean
- arbitrationBinding: boolean
- venue: string (city/state)
- governingLaw: string (state)
- juryTrialWaived: boolean

**Response Format:**
Return a JSON object with:
{
  "clauseType": "<one of the types above>",
  "subType": "<specific sub-classification if applicable>",
  "confidence": <0-1 confidence score for classification>,
  "reasoning": "<brief explanation of classification>",
  "parameters": {
    // Only include parameters that are explicitly stated in the clause text
    // Use null for parameters that cannot be determined
  },
  "parameterConfidence": <0-1 overall confidence in parameter extraction>
}

IMPORTANT: Only extract parameters that are explicitly stated in the text. Do not infer or assume values.`;
  }

  /**
   * Build user prompt with clause text and context
   */
  private buildUserPrompt(
    clauseText: string,
    heading?: string,
    contextInfo?: { gcName?: string; projectName?: string },
  ): string {
    let prompt =
      "Classify the following contract clause and extract structured parameters:\n\n";

    if (heading) {
      prompt += `**Heading:** ${heading}\n\n`;
    }

    if (contextInfo?.gcName) {
      prompt += `**General Contractor:** ${contextInfo.gcName}\n`;
    }

    if (contextInfo?.projectName) {
      prompt += `**Project:** ${contextInfo.projectName}\n`;
    }

    prompt += `\n**Clause Text:**\n${clauseText}\n\n`;
    prompt +=
      "Provide your classification and extracted parameters in the JSON format specified.";

    return prompt;
  }

  /**
   * Build system prompt for batch classification
   */
  private buildBatchSystemPrompt(): string {
    return `${this.buildSystemPrompt()}

**BATCH MODE:** You will receive multiple clauses to classify. Return a JSON object with a "clauses" array containing classification results in the same order as the input.

Response format:
{
  "clauses": [
    {
      "clauseType": "<type>",
      "subType": "<subtype>",
      "confidence": <0-1>,
      "reasoning": "<brief explanation>",
      "parameters": { ... },
      "parameterConfidence": <0-1>
    },
    ...
  ]
}`;
  }

  /**
   * Build user prompt for batch classification
   */
  private buildBatchUserPrompt(
    clauses: Array<{ text: string; heading?: string; index: number }>,
    contextInfo?: { gcName?: string; projectName?: string },
  ): string {
    let prompt = "Classify the following contract clauses:\n\n";

    if (contextInfo?.gcName) {
      prompt += `**General Contractor:** ${contextInfo.gcName}\n`;
    }

    if (contextInfo?.projectName) {
      prompt += `**Project:** ${contextInfo.projectName}\n\n`;
    }

    prompt += `---\n\n`;

    clauses.forEach((clause, i) => {
      prompt += `**Clause ${i + 1}:**\n`;
      if (clause.heading) {
        prompt += `Heading: ${clause.heading}\n`;
      }
      prompt += `Text: ${clause.text}\n\n`;
      if (i < clauses.length - 1) {
        prompt += `---\n\n`;
      }
    });

    prompt += `\nProvide classifications for all ${clauses.length} clauses in the JSON format specified.`;

    return prompt;
  }

  /**
   * Batch classify multiple clauses in a SINGLE API call (true batching)
   * This is 5x faster than sequential processing
   */
  async classifyClausesBatch(
    clauses: Array<{ text: string; heading?: string; index: number }>,
    contextInfo?: ClassificationContext,
  ): Promise<ClauseClassificationResult[]> {
    if (clauses.length === 0) {
      return [];
    }

    console.log(
      `[Classification] Batch classifying ${clauses.length} clauses in SINGLE API call...`,
    );

    try {
      const systemPrompt = this.buildBatchSystemPrompt();
      const userPrompt = this.buildBatchUserPrompt(clauses, contextInfo);

      const response = await aiGateway.execute<{
        clauses: Array<{
          clauseType: string;
          subType?: string;
          confidence?: number;
          reasoning?: string;
          parameters?: Record<string, unknown>;
          parameterConfidence?: number;
        }>
      }>({
        task: {
          type: "classification",
          complexity: "medium", // Batch classifications are more complex
          organizationId: contextInfo?.organizationId,
          analysisId: contextInfo?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "json",
        cacheTtlSeconds: 7 * 24 * 60 * 60,
      });

      const parsed = response.data;

      // Validate batch response

      if (!parsed.clauses || !Array.isArray(parsed.clauses)) {
        throw new Error("Invalid batch response format: missing clauses array");
      }

      const results: ClauseClassificationResult[] = [];

      for (let i = 0; i < clauses.length; i++) {
        const clauseResult = parsed.clauses[i];
        if (!clauseResult) {
          // Fallback for missing result
          results.push({
            clauseType: "other",
            confidence: 0,
          });
          continue;
        }

        const validTypes: ClauseType[] = [
          "indemnity",
          "payment",
          "scope_of_work",
          "schedule",
          "liquidated_damages",
          "termination",
          "dispute_resolution",
          "insurance",
          "warranty",
          "change_orders",
          "safety",
          "confidentiality",
          "other",
        ];


        const clauseType: ClauseType = validTypes.includes(clauseResult.clauseType as ClauseType)
          ? (clauseResult.clauseType as ClauseType)
          : "other";

        const extractedParameters = this.buildExtractedParameters(
          clauseType,
          clauseResult.parameters,
        );

        results.push({
          clauseType,
          subType: clauseResult.subType,
          confidence: clauseResult.confidence,
          reasoning: clauseResult.reasoning,
          extractedParameters,
          parameterConfidence: clauseResult.parameterConfidence,
        });
      }

      console.log(
        `[LLM] Batch classification complete: ${results.length} clauses processed`,
      );
      return results;
    } catch (error) {
      console.error("[LLM] Batch classification error:", error);
      // Fallback: return "other" for all clauses
      return clauses.map(() => ({
        clauseType: "other" as ClauseType,
        confidence: 0,
      }));
    }
  }

  /**
   * OLD METHOD: Batch classify multiple clauses sequentially (deprecated - use classifyClausesBatch)
   */
  async classifyClauses(
    clauses: Array<{ text: string; heading?: string }>,
    contextInfo?: { gcName?: string; projectName?: string },
  ): Promise<ClauseClassificationResult[]> {
    console.log(
      `[LLM] DEPRECATED: Sequential batch classifying ${clauses.length} clauses...`,
    );

    // Process clauses sequentially to avoid rate limits
    const results: ClauseClassificationResult[] = [];

    for (const clause of clauses) {
      const result = await this.classifyClause(
        clause.text,
        clause.heading,
        contextInfo,
      );
      results.push(result);

      // Small delay to avoid rate limits
      await new Promise((resolve) => setTimeout(resolve, 100));
    }

    console.log(`[LLM] Sequential batch classification complete`);
    return results;
  }

  /**
   * Get AI Gateway cost summary for an organization
   * (Replaces legacy cache/token metrics)
   */
  async getCostSummary(organizationId: string) {
    return costTracker.getCostSummary(organizationId);
  }
}

// Export singleton instance
export const clauseClassificationService = new ClauseClassificationService();
