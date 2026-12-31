/**
 * Summarization Service
 * Uses AI Gateway to generate executive summaries of contract analysis
 */

import type { ClauseData, RiskLevel } from "@subscore/common";
import { aiGateway } from "../ai";

export interface SummarizationInput {
  contractTitle: string;
  gcName?: string;
  projectName?: string;
  overallRiskLevel?: RiskLevel;
  overallRiskScore?: number;
  escalationLevel?: string;
  mainThemes?: string[];
  clauses: ClauseData[];
  clauseCount: number;
  organizationId?: string;
  analysisId?: string;
}

export interface SummarizationResult {
  summaryText: string;
  keyFindings: string[];
  recommendations: string[];
}

export class SummarizationService {
  /**
   * Generate executive summary of contract analysis
   */
  async generateSummary(input: SummarizationInput): Promise<SummarizationResult> {
    try {
      const systemPrompt = this.buildSystemPrompt();
      const userPrompt = this.buildUserPrompt(input);

      console.log(`[Summarization] Generating executive summary for contract: ${input.contractTitle}...`);

      const response = await aiGateway.execute<SummarizationResult>({
        task: {
          type: "summarization",
          complexity: "medium",
          organizationId: input.organizationId,
          analysisId: input.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "json",
        // Cache summaries for 1 hour since they don't change often
        cacheTtlSeconds: 3600,
      });

      console.log(
        `[Summarization] Generated summary (${response.data.summaryText?.length || 0} chars) | ` +
        `Model: ${response.model} | Cached: ${response.cached} | ${response.latencyMs}ms`
      );

      return {
        summaryText: response.data.summaryText || "",
        keyFindings: response.data.keyFindings || [],
        recommendations: response.data.recommendations || [],
      };
    } catch (error) {
      console.error("[Summarization] Summary generation error:", error);

      // Fallback to template-based summary
      return this.generateFallbackSummary(input);
    }
  }

  /**
   * Build system prompt for summarization
   */
  private buildSystemPrompt(): string {
    return `You are an expert contract analyst creating executive summaries for subcontractors. Your summaries help decision-makers quickly understand contract risks and required actions.

**Your Role:**
- Summarize complex contract analysis into clear, actionable insights
- Highlight the most critical risks and negotiation points
- Provide practical recommendations prioritized by importance
- Write in clear, professional language suitable for executives

**Summary Structure:**

Your summary should have 3 sections:

1. **Overview** (2-3 sentences):
   - Overall risk assessment
   - Contract viability (recommended action: sign, negotiate, or reject)
   - Most critical concern if any

2. **Key Findings** (3-5 bullet points):
   - Highlight critical and high-risk clauses
   - Focus on business impact (liability, cash flow, schedule, etc.)
   - Be specific about what's problematic

3. **Recommendations** (3-5 bullet points):
   - Prioritized action items
   - Start with must-negotiate items
   - Include fallback positions for critical issues
   - End with overall recommendation (legal counsel review level)

**Tone:**
- Professional but accessible
- Direct and actionable
- Balanced (acknowledge both risks and acceptable terms)
- Focus on business impact, not legal jargon

**Response Format:**
Return a JSON object with:
{
  "summaryText": "<2-3 paragraph executive summary combining all sections>",
  "keyFindings": ["<finding 1>", "<finding 2>", ...],
  "recommendations": ["<recommendation 1>", "<recommendation 2>", ...]
}

**Guidelines:**
- Keep summaryText to 300-500 words
- Use clear, simple language
- Quantify when possible (e.g., "5 high-risk clauses")
- Highlight critical items that could impact business viability`;
  }

  /**
   * Build user prompt with analysis details
   */
  private buildUserPrompt(input: SummarizationInput): string {
    let prompt = `Generate an executive summary for the following contract analysis:\n\n`;

    prompt += `**Contract:** ${input.contractTitle}\n`;

    if (input.gcName) {
      prompt += `**General Contractor:** ${input.gcName}\n`;
    }

    if (input.projectName) {
      prompt += `**Project:** ${input.projectName}\n`;
    }

    prompt += `\n**Overall Assessment:**\n`;
    prompt += `- Risk Level: ${input.overallRiskLevel || "Unknown"}\n`;
    prompt += `- Risk Score: ${input.overallRiskScore || "N/A"}/100\n`;
    prompt += `- Escalation: ${input.escalationLevel || "None"}\n`;

    if (input.mainThemes && input.mainThemes.length > 0) {
      prompt += `\n**Main Themes:**\n`;
      input.mainThemes.forEach((theme) => {
        prompt += `- ${theme}\n`;
      });
    }

    // Analyze clause distribution
    const clauseStats = this.analyzeClauseDistribution(input.clauses);
    prompt += `\n**Clause Analysis (${input.clauseCount} total):**\n`;
    prompt += `- High Risk: ${clauseStats.highRisk} clauses\n`;
    prompt += `- Medium Risk: ${clauseStats.mediumRisk} clauses\n`;
    prompt += `- Low Risk: ${clauseStats.lowRisk} clauses\n`;

    if (clauseStats.mustNegotiate > 0) {
      prompt += `- Must Negotiate: ${clauseStats.mustNegotiate} clauses\n`;
    }
    if (clauseStats.shouldNegotiate > 0) {
      prompt += `- Should Negotiate: ${clauseStats.shouldNegotiate} clauses\n`;
    }

    // List critical clauses
    const criticalClauses = input.clauses
      .filter((c) => c.adjustedRiskLevel === "high" || c.llmRiskLevel === "high")
      .slice(0, 5); // Top 5 critical clauses

    if (criticalClauses.length > 0) {
      prompt += `\n**Critical Clauses:**\n`;
      criticalClauses.forEach((clause, idx) => {
        const riskLevel = clause.adjustedRiskLevel || clause.llmRiskLevel || "unknown";
        const clauseType = clause.clauseType || "unknown";
        prompt += `${idx + 1}. Clause ${clause.index}: ${clauseType} (${riskLevel} risk)\n`;
        if (clause.llmExplanation) {
          prompt += `   ${clause.llmExplanation.substring(0, 150)}...\n`;
        }
      });
    }

    prompt += `\nProvide an executive summary in the JSON format specified.`;

    return prompt;
  }

  /**
   * Analyze clause distribution by risk level
   */
  private analyzeClauseDistribution(clauses: ClauseData[]) {
    const stats = {
      highRisk: 0,
      mediumRisk: 0,
      lowRisk: 0,
      mustNegotiate: 0,
      shouldNegotiate: 0,
    };

    for (const clause of clauses) {
      const riskLevel = clause.adjustedRiskLevel || clause.llmRiskLevel;
      if (riskLevel === "high") stats.highRisk++;
      else if (riskLevel === "medium") stats.mediumRisk++;
      else if (riskLevel === "low") stats.lowRisk++;

      // Check negotiation points
      if (clause.negotiationPoints) {
        try {
          const points = JSON.parse(clause.negotiationPoints);
          const strategy = points.strategy?.toLowerCase() || "";
          if (strategy.includes("must")) stats.mustNegotiate++;
          else if (strategy.includes("should")) stats.shouldNegotiate++;
        } catch {
          // Ignore parse errors
        }
      }
    }

    return stats;
  }

  /**
   * Generate fallback summary when LLM is unavailable
   */
  private generateFallbackSummary(input: SummarizationInput): SummarizationResult {
    const stats = this.analyzeClauseDistribution(input.clauses);

    // Build template-based summary
    let summaryText = `Contract Analysis Summary for ${input.contractTitle}\n\n`;

    summaryText += `Overall Risk Assessment: ${input.overallRiskLevel || "Unknown"} `;
    summaryText += `(Score: ${input.overallRiskScore || "N/A"}/100)\n\n`;

    summaryText += `This contract contains ${input.clauseCount} clauses, including `;
    summaryText += `${stats.highRisk} high-risk, ${stats.mediumRisk} medium-risk, and ${stats.lowRisk} low-risk provisions. `;

    if (stats.mustNegotiate > 0) {
      summaryText += `${stats.mustNegotiate} clauses require immediate negotiation. `;
    }

    if (input.escalationLevel === "mandatory_counsel_review") {
      summaryText += `\n\nThis contract requires mandatory legal counsel review due to critical risk factors. `;
      summaryText += `Do not sign without attorney consultation.`;
    } else if (input.escalationLevel === "recommended_counsel_review") {
      summaryText += `\n\nLegal counsel review is recommended before signing. `;
      summaryText += `Several provisions require careful negotiation.`;
    } else {
      summaryText += `\n\nThis contract can proceed with standard business review, though some clauses may benefit from negotiation.`;
    }

    // Key findings
    const keyFindings: string[] = [];
    if (stats.highRisk > 0) {
      keyFindings.push(`${stats.highRisk} high-risk clauses identified requiring attention`);
    }
    if (input.mainThemes && input.mainThemes.length > 0) {
      keyFindings.push(...input.mainThemes.slice(0, 3));
    }
    if (keyFindings.length === 0) {
      keyFindings.push("Overall risk level acceptable for standard business review");
    }

    // Recommendations
    const recommendations: string[] = [];
    if (stats.mustNegotiate > 0) {
      recommendations.push(`Negotiate ${stats.mustNegotiate} critical clauses before signing`);
    }
    if (stats.shouldNegotiate > 0) {
      recommendations.push(`Consider negotiating ${stats.shouldNegotiate} additional clauses`);
    }
    if (input.escalationLevel === "mandatory_counsel_review") {
      recommendations.push("Obtain legal counsel review before proceeding");
    } else if (input.escalationLevel === "recommended_counsel_review") {
      recommendations.push("Consider legal counsel review for high-risk provisions");
    }
    if (recommendations.length === 0) {
      recommendations.push("Review detailed clause analysis before making final decision");
    }

    return {
      summaryText,
      keyFindings,
      recommendations,
    };
  }
}

// Export singleton instance
export const summarizationService = new SummarizationService();
