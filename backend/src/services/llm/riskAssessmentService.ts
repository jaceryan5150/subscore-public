/**
 * Risk Assessment Service
 * Uses AI Gateway to assess risk level of contract clauses
 */

import type { RiskLevel, ClauseType } from "@subscore/common";
import { aiGateway } from "../ai";

export interface RiskAssessmentResult {
  riskLevel: RiskLevel;
  riskScore: number; // 0-100
  explanation: string;
  redFlags?: string[];
  concernAreas?: string[];
}

interface RiskAssessmentContext {
  gcName?: string;
  projectName?: string;
  riskProfileLevel?: string;
  organizationId?: string;
  analysisId?: string;
}

export class RiskAssessmentService {
  /**
   * Assess risk level of a clause using LLM
   */
  async assessClauseRisk(
    clauseText: string,
    clauseType?: ClauseType,
    subType?: string,
    contextInfo?: RiskAssessmentContext
  ): Promise<RiskAssessmentResult> {
    try {
      const systemPrompt = this.buildSystemPrompt();
      const userPrompt = this.buildUserPrompt(clauseText, clauseType, subType, contextInfo);

      console.log(`[Risk Assessment] Assessing risk for ${clauseType || "unknown"} clause (${clauseText.length} chars)...`);

      const response = await aiGateway.execute<{
        riskLevel: string;
        riskScore: number;
        explanation: string;
        redFlags?: string[];
        concernAreas?: string[];
      }>({
        task: {
          type: "analysis",
          complexity: "medium",
          organizationId: contextInfo?.organizationId,
          analysisId: contextInfo?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "json",
      });

      const parsed = response.data;

      // Validate riskLevel
      const validLevels: RiskLevel[] = ["low", "medium", "high"];
      const riskLevel = parsed.riskLevel as RiskLevel;

      if (!validLevels.includes(riskLevel)) {
        console.warn(`[Risk Assessment] Invalid riskLevel "${riskLevel}", defaulting to "medium"`);
        return {
          riskLevel: "medium",
          riskScore: 50,
          explanation: parsed.explanation || "Risk assessment failed validation",
          redFlags: parsed.redFlags || [],
          concernAreas: parsed.concernAreas || [],
        };
      }

      // Validate risk score (0-100)
      let riskScore = parsed.riskScore as number;
      if (typeof riskScore !== "number" || riskScore < 0 || riskScore > 100) {
        console.warn(`[Risk Assessment] Invalid riskScore "${riskScore}", using default based on risk level`);
        riskScore = this.getDefaultScoreForLevel(riskLevel);
      }

      console.log(
        `[Risk Assessment] Assessed as: ${riskLevel} (score: ${riskScore}) | ` +
        `Model: ${response.model} | ${response.latencyMs}ms`
      );

      return {
        riskLevel,
        riskScore,
        explanation: parsed.explanation || "",
        redFlags: parsed.redFlags || [],
        concernAreas: parsed.concernAreas || [],
      };
    } catch (error) {
      console.error("[Risk Assessment] Risk assessment error:", error);

      // Fallback to medium risk on error
      return {
        riskLevel: "medium",
        riskScore: 50,
        explanation: `Risk assessment failed: ${error instanceof Error ? error.message : "Unknown error"}`,
        redFlags: [],
        concernAreas: [],
      };
    }
  }

  /**
   * Build system prompt for risk assessment
   */
  private buildSystemPrompt(): string {
    return `You are a construction contract risk analyst specializing in subcontractor agreements. Your task is to assess the risk level of specific contract clauses from a subcontractor's perspective.

**Risk Assessment Framework:**

**HIGH RISK (70-100):**
- Broad/unlimited indemnity shifting liability beyond subcontractor's control
- Pay-if-paid clauses (payment contingent on GC being paid)
- Liquidated damages without caps or at excessive rates
- Termination for convenience without compensation
- Waivers of consequential damages favoring only GC
- No-damage-for-delay clauses
- Short notice periods combined with harsh consequences
- Unlimited liability exposure
- Required insurance far exceeding project value
- Jurisdiction/venue clauses significantly disadvantaging sub

**MEDIUM RISK (40-69):**
- Limited/comparative indemnity (proportional to fault)
- Pay-when-paid clauses (reasonable payment delay)
- Liquidated damages with reasonable caps
- Termination for cause with cure period
- Standard warranty periods (1-2 years)
- Retainage within industry norms (5-10%)
- Change order process requiring written approval
- Standard dispute resolution (mediation then arbitration)
- Reasonable insurance requirements
- Standard confidentiality obligations

**LOW RISK (0-39):**
- Mutual indemnity provisions
- Prompt payment terms (30 days or less)
- No liquidated damages or very low rates
- Balanced termination rights
- Short warranty periods with clear scope
- Low/no retainage
- Collaborative change process
- Mutual venue selection
- Reasonable insurance coverage
- Protective clauses for subcontractor

**Response Format:**
Return a JSON object with:
{
  "riskLevel": "<low|medium|high>",
  "riskScore": <0-100 integer>,
  "explanation": "<2-3 sentence explanation of the risk assessment>",
  "redFlags": ["<specific problematic terms>"],
  "concernAreas": ["<areas of concern for negotiation>"]
}

Focus on:
1. How the clause shifts risk to the subcontractor
2. Financial exposure and cash flow impact
3. Operational constraints and compliance difficulty
4. Balance of rights between parties
5. Industry standard vs. one-sided terms`;
  }

  /**
   * Build user prompt with clause text and context
   */
  private buildUserPrompt(
    clauseText: string,
    clauseType?: ClauseType,
    subType?: string,
    contextInfo?: { gcName?: string; projectName?: string; riskProfileLevel?: string }
  ): string {
    let prompt = "Assess the risk level of the following contract clause from a subcontractor's perspective:\\n\\n";

    if (clauseType) {
      prompt += `**Clause Type:** ${clauseType}`;
      if (subType) {
        prompt += ` (${subType})`;
      }
      prompt += "\\n\\n";
    }

    if (contextInfo?.gcName) {
      prompt += `**General Contractor:** ${contextInfo.gcName}\\n`;
    }

    if (contextInfo?.projectName) {
      prompt += `**Project:** ${contextInfo.projectName}\\n`;
    }

    if (contextInfo?.riskProfileLevel) {
      prompt += `**Organization Risk Tolerance:** ${contextInfo.riskProfileLevel}\\n`;
    }

    prompt += `\\n**Clause Text:**\\n${clauseText}\\n\\n`;
    prompt += "Provide your risk assessment in the JSON format specified.";

    return prompt;
  }

  /**
   * Get default risk score based on risk level
   */
  private getDefaultScoreForLevel(level: RiskLevel): number {
    switch (level) {
      case "low":
        return 20;
      case "medium":
        return 50;
      case "high":
        return 80;
      default:
        return 50;
    }
  }
}

// Export singleton instance
export const riskAssessmentService = new RiskAssessmentService();
