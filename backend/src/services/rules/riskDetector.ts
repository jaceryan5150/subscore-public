/**
 * Risk Detector
 * Pattern-based rules for detecting high-risk terms without LLM
 * Used as fallback or to augment LLM risk assessments
 */

import type { RiskLevel, ClauseType } from "@subscore/common";

export interface RiskDetectionResult {
  riskLevel: RiskLevel;
  riskScore: number; // 0-100
  ruleHits: string[]; //Rules that were triggered
  tags: string[]; // Risk tags
  riskAdjustment: number; // Adjustment to LLM score (-50 to +50)
  explanation: string;
}

export class RiskDetector {
  /**
   * Detect risk using pattern matching
   * Returns risk assessment based on clause content
   */
  detectRisk(
    text: string,
    clauseType?: ClauseType,
    subType?: string,
    heading?: string
  ): RiskDetectionResult {
    const lowerText = text.toLowerCase();
    const lowerHeading = heading?.toLowerCase() || "";
    const combinedText = `${lowerHeading} ${lowerText}`;

    const ruleHits: string[] = [];
    const tags: string[] = [];
    let riskScore = 50; // Start at medium

    // Check high-risk patterns
    const highRiskHints = this.checkHighRiskPatterns(combinedText, clauseType);
    ruleHits.push(...highRiskHints.rules);
    tags.push(...highRiskHints.tags);
    riskScore += highRiskHints.adjustment;

    // Check medium-risk patterns
    const mediumRiskHints = this.checkMediumRiskPatterns(combinedText, clauseType);
    ruleHits.push(...mediumRiskHints.rules);
    tags.push(...mediumRiskHints.tags);
    riskScore += mediumRiskHints.adjustment;

    // Check protective/low-risk patterns
    const lowRiskHints = this.checkLowRiskPatterns(combinedText, clauseType);
    ruleHits.push(...lowRiskHints.rules);
    tags.push(...lowRiskHints.tags);
    riskScore += lowRiskHints.adjustment;

    // Clause-type specific adjustments
    const typeAdjustment = this.getClauseTypeBaseRisk(clauseType, subType);
    riskScore += typeAdjustment.adjustment;
    if (typeAdjustment.tag) {
      tags.push(typeAdjustment.tag);
    }

    // Clamp score to 0-100
    riskScore = Math.max(0, Math.min(100, riskScore));

    // Determine risk level from score
    const riskLevel = this.scoreToLevel(riskScore);

    // Calculate adjustment (difference from medium baseline of 50)
    const riskAdjustment = riskScore - 50;

    // Build explanation
    const explanation = this.buildExplanation(ruleHits, tags, riskLevel, riskScore);

    return {
      riskLevel,
      riskScore,
      ruleHits,
      tags,
      riskAdjustment,
      explanation,
    };
  }

  /**
   * Check for high-risk patterns (increase risk score)
   */
  private checkHighRiskPatterns(text: string, clauseType?: ClauseType): {
    rules: string[];
    tags: string[];
    adjustment: number;
  } {
    const rules: string[] = [];
    const tags: string[] = [];
    let adjustment = 0;

    // Broad indemnity patterns (very high risk)
    if (/\\bto\\s+the\\s+(fullest|greatest|maximum)\\s+extent\\b/i.test(text)) {
      rules.push("broad-indemnity");
      tags.push("unlimited-liability");
      adjustment += 25;
    }

    if (/\\bindemnif(y|ication).*\\bwhether\\s+or\\s+not\\s+caused\\s+by\\b/i.test(text)) {
      rules.push("indemnity-regardless-of-fault");
      tags.push("unlimited-liability");
      adjustment += 30;
    }

    // Pay-if-paid (very high cash flow risk)
    if (/\\bpay\\s+if\\s+paid\\b/i.test(text)) {
      rules.push("pay-if-paid");
      tags.push("cash-flow-risk", "shifted-risk");
      adjustment += 35;
    }

    // No damage for delay
    if (/\\bno\\s+(damages?|compensation)\\s+(for|due\\s+to|resulting\\s+from)\\s+delay/i.test(text)) {
      rules.push("no-damage-for-delay");
      tags.push("schedule-risk", "shifted-risk");
      adjustment += 30;
    }

    // Waiver of consequential damages (one-sided)
    if (/\\bwaive.*consequential\\s+damages?\\b/i.test(text) && !/\\bmutual(ly)?\\b/i.test(text)) {
      rules.push("one-sided-consequential-waiver");
      tags.push("liability-imbalance");
      adjustment += 20;
    }

    // Termination for convenience without compensation
    if (
      /\\bterminat(e|ion)\\s+for\\s+convenience\\b/i.test(text) &&
      !/\\bcompensation|payment|reimburse/i.test(text)
    ) {
      rules.push("termination-convenience-no-compensation");
      tags.push("termination-risk", "cash-flow-risk");
      adjustment += 25;
    }

    // Unlimited liquidated damages
    if (
      /\\bliquidated\\s+damages?\\b/i.test(text) &&
      !/\\bcap(ped)?|limit(ed)?|maximum|not\\s+to\\s+exceed/i.test(text)
    ) {
      rules.push("uncapped-liquidated-damages");
      tags.push("financial-risk");
      adjustment += 20;
    }

    // Short cure periods
    if (/\\b(one|1|two|2|three|3)\\s+day(s)?\\s+(notice|cure)/i.test(text)) {
      rules.push("short-cure-period");
      tags.push("operational-risk");
      adjustment += 15;
    }

    // Flow-down clauses
    if (/\\bflow\\s*down|incorporate.*by\\s+reference.*prime\\s+contract/i.test(text)) {
      rules.push("flow-down-clause");
      tags.push("hidden-obligations");
      adjustment += 20;
    }

    return { rules, tags, adjustment };
  }

  /**
   * Check for medium-risk patterns
   */
  private checkMediumRiskPatterns(text: string, clauseType?: ClauseType): {
    rules: string[];
    tags: string[];
    adjustment: number;
  } {
    const rules: string[] = [];
    const tags: string[] = [];
    let adjustment = 0;

    // Pay-when-paid (medium cash flow risk)
    if (/\\bpay\\s+when\\s+paid\\b/i.test(text)) {
      rules.push("pay-when-paid");
      tags.push("cash-flow-risk");
      adjustment += 10;
    }

    // Comparative/limited indemnity (acceptable)
    if (/\\bcomparative\\s+(fault|negligence)|proportional|to\\s+the\\s+extent\\s+caused\\s+by/i.test(text)) {
      rules.push("limited-indemnity");
      tags.push("balanced-risk");
      adjustment += 5; // Slight increase but acceptable
    }

    // High retainage
    if (/\\bretainage\\b/i.test(text)) {
      const retainageMatch = text.match(/\\b(\\d+)\\s*%\\s+retainage\\b/i);
      if (retainageMatch) {
        const percentage = parseInt(retainageMatch[1]);
        if (percentage > 10) {
          rules.push("high-retainage");
          tags.push("cash-flow-risk");
          adjustment += 15;
        } else if (percentage > 5) {
          rules.push("standard-retainage");
          tags.push("cash-flow-risk");
          adjustment += 5;
        }
      } else {
        // Retainage mentioned but no percentage
        rules.push("retainage-present");
        tags.push("cash-flow-risk");
        adjustment += 5;
      }
    }

    // Long warranty periods
    if (/\\bwarrant(y|ies).*\\b(\\d+)\\s+year(s)?\\b/i.test(text)) {
      const warrantyMatch = text.match(/\\b(\\d+)\\s+year(s)?\\b/i);
      if (warrantyMatch) {
        const years = parseInt(warrantyMatch[1]);
        if (years > 3) {
          rules.push("long-warranty-period");
          tags.push("long-term-liability");
          adjustment += 10;
        }
      }
    }

    return { rules, tags, adjustment };
  }

  /**
   * Check for protective/low-risk patterns (decrease risk score)
   */
  private checkLowRiskPatterns(text: string, clauseType?: ClauseType): {
    rules: string[];
    tags: string[];
    adjustment: number;
  } {
    const rules: string[] = [];
    const tags: string[] = [];
    let adjustment = 0;

    // Mutual indemnity
    if (/\\bmutual(ly)?\\s+indemnif/i.test(text)) {
      rules.push("mutual-indemnity");
      tags.push("balanced-risk");
      adjustment -= 15;
    }

    // Prompt payment terms (30 days or less)
    if (/\\b(payment|pay).*\\b(within|\\d+)\\s+(\\d+)?\\s*day(s)?\\b/i.test(text)) {
      const daysMatch = text.match(/\\b(within|\\d+)\\s+(\\d+)?\\s*day(s)?\\b/i);
      if (daysMatch) {
        // Extract number of days
        const daysStr = daysMatch[2] || daysMatch[1];
        const days = parseInt(daysStr);
        if (!isNaN(days) && days <= 30) {
          rules.push("prompt-payment");
          tags.push("favorable-payment");
          adjustment -= 10;
        }
      }
    }

    // Mutual termination rights
    if (
      /\\bterminat(e|ion)\\b/i.test(text) &&
      /\\beither\\s+party|both\\s+parties|mutual(ly)?/i.test(text)
    ) {
      rules.push("mutual-termination");
      tags.push("balanced-rights");
      adjustment -= 5;
    }

    // Capped liquidated damages
    if (/\\bliquidated\\s+damages?\\b.*\\b(cap(ped)?|limit(ed)?|not\\s+to\\s+exceed)/i.test(text)) {
      rules.push("capped-liquidated-damages");
      tags.push("limited-liability");
      adjustment -= 10;
    }

    // Reasonable cure period
    if (/\\b(seven|7|ten|10|fourteen|14|fifteen|15|thirty|30)\\s+day(s)?\\s+(notice|cure)/i.test(text)) {
      rules.push("reasonable-cure-period");
      tags.push("fair-process");
      adjustment -= 5;
    }

    return { rules, tags, adjustment };
  }

  /**
   * Get base risk adjustment for clause type
   */
  private getClauseTypeBaseRisk(clauseType?: ClauseType, subType?: string): {
    adjustment: number;
    tag?: string;
  } {
    if (!clauseType) {
      return { adjustment: 0 };
    }

    switch (clauseType) {
      case "indemnity":
        return { adjustment: 15, tag: "indemnity-clause" };
      case "liquidated_damages":
        return { adjustment: 10, tag: "liquidated-damages-clause" };
      case "payment":
        if (subType === "pay_if_paid") {
          return { adjustment: 20, tag: "payment-risk" };
        }
        if (subType === "pay_when_paid") {
          return { adjustment: 5, tag: "payment-risk" };
        }
        return { adjustment: 0 };
      case "termination":
        if (subType === "for_convenience") {
          return { adjustment: 10, tag: "termination-risk" };
        }
        return { adjustment: 5 };
      case "warranty":
        return { adjustment: 5, tag: "warranty-clause" };
      case "schedule":
        if (subType === "time_is_essence") {
          return { adjustment: 10, tag: "schedule-risk" };
        }
        return { adjustment: 0 };
      case "scope_of_work":
      case "insurance":
      case "dispute_resolution":
      case "change_orders":
      case "safety":
      case "confidentiality":
        return { adjustment: 0 };
      case "other":
      default:
        return { adjustment: 0 };
    }
  }

  /**
   * Convert risk score to risk level
   */
  private scoreToLevel(score: number): RiskLevel {
    if (score >= 70) return "high";
    if (score >= 40) return "medium";
    return "low";
  }

  /**
   * Build explanation from rule hits and tags
   */
  private buildExplanation(ruleHits: string[], tags: string[], riskLevel: RiskLevel, riskScore: number): string {
    if (ruleHits.length === 0) {
      return `No specific risk patterns detected. Risk level: ${riskLevel} (score: ${riskScore}).`;
    }

    const uniqueTags = [...new Set(tags)];
    const tagsSummary = uniqueTags.length > 0 ? ` Tags: ${uniqueTags.join(", ")}.` : "";

    return `Detected ${ruleHits.length} risk pattern(s): ${ruleHits.join(", ")}. Risk level: ${riskLevel} (score: ${riskScore}).${tagsSummary}`;
  }
}

// Export singleton instance
export const riskDetector = new RiskDetector();
