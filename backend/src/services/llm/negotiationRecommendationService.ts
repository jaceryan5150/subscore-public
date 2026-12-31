/**
 * Negotiation Recommendation Service
 * Uses AI Gateway to generate negotiation strategies and recommendations for contract clauses
 */

import type { RiskLevel, ClauseType } from "@subscore/common";
import { aiGateway } from "../ai";

export interface SurgicalEdit {
  text: string;
  rationale: string;
  confidence: number; // 0-100
  changedPhrases: Array<{
    original: string;
    replacement: string;
  }>;
}

export interface NegotiationRecommendation {
  // DEPRECATED - kept for backward compatibility
  suggestedRevision?: string;

  negotiationPoints: string[];
  strategy: string;
  priority: "must_negotiate" | "should_negotiate" | "acceptable_with_conditions" | "acceptable";
  fallbackPosition?: string;

  // NEW: Two-tier surgical edits
  safeEdit?: SurgicalEdit;
  stretchEdit?: SurgicalEdit;
  editStrategy?: "surgical" | "moderate" | "comprehensive";
}

interface NegotiationContext {
  gcName?: string;
  projectName?: string;
  riskProfileLevel?: string;
  organizationId?: string;
  analysisId?: string;
}

export class NegotiationRecommendationService {
  /**
   * Check if surgical edits should be generated
   * Only generate for HIGH risk + must/should negotiate
   */
  private shouldGenerateSurgicalEdits(
    riskLevel?: RiskLevel,
    riskScore?: number
  ): boolean {
    // Only generate for HIGH risk
    if (riskLevel !== "high" && (riskScore === undefined || riskScore < 70)) {
      return false;
    }

    return true;
  }

  /**
   * C4 fix: the model is prompted for "EXACT phrases" drawn from the clause, but the
   * returned `original` strings were copied through with only `|| []` — nothing
   * verified they actually occur in the clause. A hallucinated or paraphrased
   * `original` would be surfaced to the user as a real span to change (and would
   * silently no-op any find/replace). Keep only phrases whose `original` is a
   * whitespace/quote-normalized, case-insensitive substring of the clause text;
   * drop the rest and log. Never surface an `original` that isn't a verified substring.
   */
  private verifyChangedPhrases(
    clauseText: string,
    phrases?: Array<{ original: string; replacement: string }>
  ): Array<{ original: string; replacement: string }> {
    if (!phrases || phrases.length === 0) return [];

    const normalize = (s: string): string =>
      s
        .replace(/[\u2018\u2019\u201B\u2032]/g, "'") // smart single quotes/prime → '
        .replace(/[\u201C\u201D\u201F\u2033]/g, '"') // smart double quotes/prime → "
        .replace(/\s+/g, " ")
        .trim()
        .toLowerCase();

    const haystack = normalize(clauseText);

    const verified = phrases.filter((p) => {
      const needle = normalize(p?.original ?? "");
      return needle.length > 0 && haystack.includes(needle);
    });

    const dropped = phrases.length - verified.length;
    if (dropped > 0) {
      console.warn(
        `[Negotiation] Dropped ${dropped} changedPhrase(s) whose "original" was not a ` +
          `verified substring of the clause text (C4 guard).`
      );
    }

    return verified;
  }

  /**
   * Generate negotiation recommendations for a clause
   */
  async generateRecommendations(
    clauseText: string,
    clauseType?: ClauseType,
    subType?: string,
    riskLevel?: RiskLevel,
    riskScore?: number,
    riskExplanation?: string,
    contextInfo?: NegotiationContext
  ): Promise<NegotiationRecommendation> {
    try {
      const systemPrompt = this.buildSystemPrompt();
      const userPrompt = this.buildUserPrompt(
        clauseText,
        clauseType,
        subType,
        riskLevel,
        riskScore,
        riskExplanation,
        contextInfo
      );

      console.log(`[Negotiation] Generating recommendations for ${clauseType || "unknown"} clause (risk: ${riskLevel})...`);

      const response = await aiGateway.execute<{
        priority: string;
        strategy: string;
        negotiationPoints: string[];
        fallbackPosition?: string;
        suggestedRevision?: string;
        safeEdit?: {
          text: string;
          rationale: string;
          confidence?: number;
          changedPhrases?: Array<{ original: string; replacement: string }>;
        };
        stretchEdit?: {
          text: string;
          rationale: string;
          confidence?: number;
          changedPhrases?: Array<{ original: string; replacement: string }>;
        };
        editStrategy?: string;
      }>({
        task: {
          type: "generation",
          complexity: "high", // Negotiation requires careful reasoning
          organizationId: contextInfo?.organizationId,
          analysisId: contextInfo?.analysisId,
        },
        systemPrompt,
        userPrompt,
        responseFormat: "json",
      });

      const parsed = response.data;

      // Validate priority
      const validPriorities = ["must_negotiate", "should_negotiate", "acceptable_with_conditions", "acceptable"];
      const priority = validPriorities.includes(parsed.priority) ? parsed.priority : "should_negotiate";

      // Parse two-tier surgical edits
      const safeEdit = parsed.safeEdit ? {
        text: parsed.safeEdit.text,
        rationale: parsed.safeEdit.rationale,
        confidence: parsed.safeEdit.confidence || 85,
        changedPhrases: this.verifyChangedPhrases(clauseText, parsed.safeEdit.changedPhrases),
      } : undefined;

      const stretchEdit = parsed.stretchEdit ? {
        text: parsed.stretchEdit.text,
        rationale: parsed.stretchEdit.rationale,
        confidence: parsed.stretchEdit.confidence || 70,
        changedPhrases: this.verifyChangedPhrases(clauseText, parsed.stretchEdit.changedPhrases),
      } : undefined;

      console.log(
        `[Negotiation] Generated recommendations: ${priority}, Safe=${!!safeEdit}, Stretch=${!!stretchEdit} | ` +
        `Model: ${response.model} | ${response.latencyMs}ms`
      );

      return {
        // Keep backward compatibility
        suggestedRevision: parsed.suggestedRevision || safeEdit?.text,
        negotiationPoints: parsed.negotiationPoints || [],
        strategy: parsed.strategy || "",
        priority: priority as NegotiationRecommendation["priority"],
        fallbackPosition: parsed.fallbackPosition,
        // NEW: Two-tier surgical edits
        safeEdit,
        stretchEdit,
        editStrategy: (parsed.editStrategy as NegotiationRecommendation["editStrategy"]) || "surgical",
      };
    } catch (error) {
      console.error("[Negotiation] Recommendation generation error:", error);

      // Fallback recommendations based on risk level
      return this.generateFallbackRecommendations(riskLevel, clauseType);
    }
  }

  /**
   * Build system prompt for negotiation recommendations with surgical edit philosophy
   */
  private buildSystemPrompt(): string {
    return `You are an expert construction contract negotiator advising subcontractors. Your task is to provide TWO TIERS of surgical, minimal edits for contract clauses, plus negotiation strategy.

**CRITICAL: SURGICAL EDITING PHILOSOPHY**

Your edits must be SURGICAL, not WHOLESALE. GCs reject wholesale rewrites as "non-starters."

✅ GOOD - Surgical Edits (Minimal Changes):
- "60 days" → "30 days"
- "unlimited liability" → "liability capped at contract value"
- "may terminate for convenience" → "may terminate for convenience with 30 days notice and payment for work performed"
- "pay if paid" → "pay when paid within 30 days"

❌ BAD - Wholesale Rewrites:
- Do NOT rewrite entire clauses from scratch
- Do NOT change legal structure significantly
- Do NOT add multiple new concepts in one edit
- Do NOT alter clauses beyond the specific risk

**TWO-TIER SYSTEM**

Generate TWO distinct revision options for each high-risk clause:

1. **SAFE EDIT** (Conservative, 85-95% acceptance likelihood)
   - Minimal change to reduce most critical risk
   - Industry-standard language
   - Easy to justify: "This is standard in our industry"
   - Focus on ONE key risk element

   Example: "60 days" → "45 days" (splitting the difference)

2. **STRETCH EDIT** (Aggressive, 60-75% acceptance likelihood)
   - More favorable to subcontractor
   - Still reasonable and defensible
   - May require stronger negotiation
   - Can address 2-3 related issues

   Example: "60 days" → "30 days" (ideal position)

**CHANGED PHRASES TRACKING**

For each edit, identify the EXACT phrases being changed:
- Extract the original problematic phrase
- Show the replacement phrase
- This helps users understand what's changing

**Priority Levels** (for prioritization guidance):
- must_negotiate: Critical business-sinking issues
- should_negotiate: Significant concerns worth addressing
- acceptable_with_conditions: Manageable if conditions met
- acceptable: Industry standard or favorable

**RESPONSE FORMAT**

Return JSON with TWO-TIER structure:

{
  "priority": "<must_negotiate|should_negotiate|acceptable_with_conditions|acceptable>",
  "strategy": "<2-3 sentence overall negotiation strategy>",
  "negotiationPoints": ["<talking point 1>", "<talking point 2>", ...],
  "fallbackPosition": "<acceptable compromise, if applicable>",

  "safeEdit": {
    "text": "<minimally edited clause text>",
    "rationale": "<why this is safe and likely to be accepted>",
    "confidence": <85-95>,
    "changedPhrases": [
      {"original": "<exact phrase>", "replacement": "<new phrase>"}
    ]
  },

  "stretchEdit": {
    "text": "<more favorable edited clause text>",
    "rationale": "<why this is still reasonable to request>",
    "confidence": <60-80>,
    "changedPhrases": [
      {"original": "<exact phrase>", "replacement": "<new phrase>"}
    ]
  },

  "editStrategy": "surgical"
}

**EXAMPLES OF SURGICAL EDITS**

Example 1: Liquidated Damages
Original: "Contractor shall pay $5,000 per day for each day of delay, with no cap."

SAFE EDIT:
- Text: "Contractor shall pay $5,000 per day for each day of delay, capped at 10% of contract value."
- Changed: [{"original": "with no cap", "replacement": "capped at 10% of contract value"}]
- Rationale: "Industry standard cap protects from unlimited exposure"
- Confidence: 90

STRETCH EDIT:
- Text: "Contractor shall pay $2,500 per day for each day of delay, capped at 5% of contract value."
- Changed: [{"original": "$5,000", "replacement": "$2,500"}, {"original": "with no cap", "replacement": "capped at 5% of contract value"}]
- Rationale: "Lower daily rate more proportional to actual damages; 5% cap aligns with AIA standards"
- Confidence: 70

Example 2: Payment Terms
Original: "Subcontractor shall be paid if and when General Contractor receives payment from Owner."

SAFE EDIT:
- Text: "Subcontractor shall be paid when General Contractor receives payment from Owner, but in no event later than 45 days after invoice."
- Changed: [{"original": "if and", "replacement": "when"}, {"original": "", "replacement": "but in no event later than 45 days after invoice"}]
- Rationale: "Changes conditional pay-if-paid to pay-when-paid with reasonable time limit"
- Confidence: 85

STRETCH EDIT:
- Text: "Subcontractor shall be paid within 30 days of invoice, regardless of General Contractor's payment status."
- Changed: [{"original": "if and when General Contractor receives payment from Owner", "replacement": "within 30 days of invoice, regardless of General Contractor's payment status"}]
- Rationale: "Eliminates payment risk entirely; standard for subcontractor-friendly contracts"
- Confidence: 65

**GUIDELINES**

1. **Specificity**: Target exact problematic terms, not entire clauses
2. **Minimal Change**: Change only what's necessary to reduce risk
3. **Two Clear Tiers**: Safe should be noticeably more conservative than Stretch
4. **Confidence Scoring**: Safe 85-95, Stretch 60-80
5. **Always Provide Both**: Even if clause is very risky, provide both tiers
6. **Legal Soundness**: All edits must be legally coherent
7. **Business Context**: Consider GC relationship and market dynamics

**WHAT NOT TO DO**

- ❌ Don't rewrite clauses from scratch
- ❌ Don't add multiple new concepts in Safe Edit
- ❌ Don't make Stretch Edit unreasonable or absurd
- ❌ Don't generate edits for low-risk or acceptable clauses
- ❌ Don't change legal structure unless absolutely necessary
- ❌ Don't be vague about what changed`;
  }

  /**
   * Build user prompt with clause details
   */
  private buildUserPrompt(
    clauseText: string,
    clauseType?: ClauseType,
    subType?: string,
    riskLevel?: RiskLevel,
    riskScore?: number,
    riskExplanation?: string,
    contextInfo?: { gcName?: string; projectName?: string; riskProfileLevel?: string }
  ): string {
    let prompt = "Generate negotiation recommendations for the following contract clause:\\n\\n";

    if (clauseType) {
      prompt += `**Clause Type:** ${clauseType}`;
      if (subType) {
        prompt += ` (${subType})`;
      }
      prompt += "\\n";
    }

    if (riskLevel && riskScore) {
      prompt += `**Risk Assessment:** ${riskLevel} (score: ${riskScore}/100)\\n`;
    }

    if (riskExplanation) {
      prompt += `**Risk Analysis:** ${riskExplanation}\\n`;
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
    prompt += "Provide TWO-TIER surgical edits (Safe + Stretch) with specific phrase changes in the JSON format specified.";

    return prompt;
  }

  /**
   * Generate fallback recommendations when LLM is unavailable
   */
  private generateFallbackRecommendations(
    riskLevel?: RiskLevel,
    _clauseType?: ClauseType
  ): NegotiationRecommendation {
    // Default recommendations based on risk level
    if (riskLevel === "high") {
      return {
        priority: "must_negotiate",
        strategy: "This high-risk clause requires negotiation to protect your business interests.",
        negotiationPoints: [
          "Request modifications to reduce unlimited liability exposure",
          "Negotiate caps or limitations on financial risk",
          "Seek more balanced risk allocation between parties",
        ],
        fallbackPosition: "Consider walking away if critical terms cannot be negotiated.",
      };
    }

    if (riskLevel === "medium") {
      return {
        priority: "should_negotiate",
        strategy: "Address concerns about this clause during negotiations.",
        negotiationPoints: [
          "Discuss concerns with the general contractor",
          "Request clarifications or modifications to reduce risk",
          "Ensure terms are industry-standard and reasonable",
        ],
      };
    }

    // Low risk or unknown
    return {
      priority: "acceptable",
      strategy: "This clause appears acceptable as written.",
      negotiationPoints: ["Review with legal counsel if concerned", "Ensure you can comply with all requirements"],
    };
  }
}

// Export singleton instance
export const negotiationRecommendationService = new NegotiationRecommendationService();
