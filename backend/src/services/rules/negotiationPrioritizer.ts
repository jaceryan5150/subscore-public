/**
 * Negotiation Prioritizer
 * Rules-based prioritization of clauses for negotiation
 * Determines which clauses are must-negotiate, should-negotiate, or acceptable
 */

import type { RiskLevel, ClauseType } from "@subscore/common";

export type NegotiationPriority = "must_negotiate" | "should_negotiate" | "acceptable_with_conditions" | "acceptable";

export interface PrioritizationResult {
  priority: NegotiationPriority;
  priorityScore: number; // 0-100, higher = more important
  reasons: string[];
  isCritical: boolean;
}

export class NegotiationPrioritizer {
  /**
   * Prioritize a clause for negotiation based on risk and type
   */
  prioritize(
    riskLevel?: RiskLevel,
    riskScore?: number,
    clauseType?: ClauseType,
    subType?: string,
    ruleHits?: string[],
    tags?: string[]
  ): PrioritizationResult {
    const reasons: string[] = [];
    let priorityScore = 50; // Start at medium
    let isCritical = false;

    // Risk level baseline
    if (riskLevel === "high") {
      priorityScore = 80;
      reasons.push("High risk clause");
    } else if (riskLevel === "medium") {
      priorityScore = 50;
    } else if (riskLevel === "low") {
      priorityScore = 20;
    }

    // Adjust based on specific clause types
    const typeAdjustment = this.getClauseTypeAdjustment(clauseType, subType);
    priorityScore += typeAdjustment.adjustment;
    if (typeAdjustment.reason) {
      reasons.push(typeAdjustment.reason);
    }
    if (typeAdjustment.critical) {
      isCritical = true;
    }

    // Adjust based on specific rule hits
    const ruleAdjustment = this.getRuleHitsAdjustment(ruleHits || []);
    priorityScore += ruleAdjustment.adjustment;
    reasons.push(...ruleAdjustment.reasons);
    if (ruleAdjustment.critical) {
      isCritical = true;
    }

    // Adjust based on tags
    const tagAdjustment = this.getTagsAdjustment(tags || []);
    priorityScore += tagAdjustment.adjustment;
    reasons.push(...tagAdjustment.reasons);

    // Clamp score to 0-100
    priorityScore = Math.max(0, Math.min(100, priorityScore));

    // Determine priority level
    const priority = this.scoreToPriority(priorityScore, isCritical);

    return {
      priority,
      priorityScore,
      reasons,
      isCritical,
    };
  }

  /**
   * Get adjustment based on clause type
   */
  private getClauseTypeAdjustment(clauseType?: ClauseType, subType?: string): {
    adjustment: number;
    reason?: string;
    critical?: boolean;
  } {
    if (!clauseType) {
      return { adjustment: 0 };
    }

    switch (clauseType) {
      case "indemnity":
        if (subType === "broad_indemnity") {
          return {
            adjustment: 20,
            reason: "Broad indemnity clause requires careful review",
            critical: true,
          };
        }
        return { adjustment: 15, reason: "Indemnity clause affects liability exposure" };

      case "payment":
        if (subType === "pay_if_paid") {
          return {
            adjustment: 30,
            reason: "Pay-if-paid creates significant cash flow risk",
            critical: true,
          };
        }
        if (subType === "pay_when_paid") {
          return { adjustment: 10, reason: "Pay-when-paid delays payment" };
        }
        if (subType === "retainage") {
          return { adjustment: 5, reason: "Retainage affects cash flow" };
        }
        return { adjustment: 0 };

      case "liquidated_damages":
        return { adjustment: 15, reason: "Liquidated damages require negotiation of caps and rates", critical: true };

      case "termination":
        if (subType === "for_convenience") {
          return { adjustment: 15, reason: "Termination for convenience should include compensation" };
        }
        return { adjustment: 5, reason: "Review termination terms" };

      case "warranty":
        return { adjustment: 5, reason: "Warranty period and scope should be reasonable" };

      case "schedule":
        if (subType === "time_is_essence") {
          return { adjustment: 10, reason: "Time-is-of-essence adds schedule pressure" };
        }
        return { adjustment: 0 };

      case "insurance":
        return { adjustment: 5, reason: "Verify insurance requirements are achievable" };

      case "scope_of_work":
      case "dispute_resolution":
      case "change_orders":
      case "safety":
      case "confidentiality":
      case "other":
      default:
        return { adjustment: 0 };
    }
  }

  /**
   * Get adjustment based on rule hits
   */
  private getRuleHitsAdjustment(ruleHits: string[]): {
    adjustment: number;
    reasons: string[];
    critical?: boolean;
  } {
    const reasons: string[] = [];
    let adjustment = 0;
    let critical = false;

    for (const rule of ruleHits) {
      switch (rule) {
        // Critical patterns
        case "pay-if-paid":
          adjustment += 30;
          reasons.push("Must negotiate pay-if-paid clause");
          critical = true;
          break;
        case "broad-indemnity":
        case "indemnity-regardless-of-fault":
          adjustment += 25;
          reasons.push("Must limit unlimited indemnity");
          critical = true;
          break;
        case "no-damage-for-delay":
          adjustment += 25;
          reasons.push("Must negotiate no-damage-for-delay provision");
          critical = true;
          break;
        case "uncapped-liquidated-damages":
          adjustment += 20;
          reasons.push("Must add cap to liquidated damages");
          critical = true;
          break;
        case "termination-convenience-no-compensation":
          adjustment += 20;
          reasons.push("Must negotiate compensation for termination");
          critical = true;
          break;
        case "flow-down-clause":
          adjustment += 15;
          reasons.push("Review and limit flow-down provisions");
          critical = true;
          break;

        // Important patterns
        case "pay-when-paid":
          adjustment += 10;
          reasons.push("Negotiate payment timing");
          break;
        case "high-retainage":
          adjustment += 10;
          reasons.push("Negotiate retainage percentage");
          break;
        case "short-cure-period":
          adjustment += 10;
          reasons.push("Negotiate longer cure period");
          break;
        case "one-sided-consequential-waiver":
          adjustment += 15;
          reasons.push("Request mutual consequential damages waiver");
          break;
        case "long-warranty-period":
          adjustment += 5;
          reasons.push("Discuss warranty period");
          break;

        // Protective patterns (reduce priority)
        case "mutual-indemnity":
        case "prompt-payment":
        case "mutual-termination":
        case "capped-liquidated-damages":
        case "reasonable-cure-period":
          adjustment -= 5;
          break;
      }
    }

    return { adjustment, reasons, critical };
  }

  /**
   * Get adjustment based on tags
   */
  private getTagsAdjustment(tags: string[]): {
    adjustment: number;
    reasons: string[];
  } {
    const reasons: string[] = [];
    let adjustment = 0;

    for (const tag of tags) {
      switch (tag) {
        case "unlimited-liability":
          adjustment += 15;
          reasons.push("Address unlimited liability exposure");
          break;
        case "cash-flow-risk":
          adjustment += 10;
          reasons.push("Protect cash flow");
          break;
        case "shifted-risk":
          adjustment += 10;
          reasons.push("Negotiate more balanced risk allocation");
          break;
        case "financial-risk":
          adjustment += 10;
          reasons.push("Limit financial exposure");
          break;
        case "termination-risk":
          adjustment += 8;
          reasons.push("Clarify termination rights");
          break;
        case "schedule-risk":
          adjustment += 5;
          reasons.push("Review schedule obligations");
          break;
        case "hidden-obligations":
          adjustment += 10;
          reasons.push("Clarify scope and obligations");
          break;

        // Positive tags (reduce priority)
        case "balanced-risk":
        case "fair-process":
        case "favorable-payment":
        case "balanced-rights":
        case "limited-liability":
          adjustment -= 5;
          break;
      }
    }

    return { adjustment, reasons };
  }

  /**
   * Convert priority score to priority level
   */
  private scoreToPriority(score: number, isCritical: boolean): NegotiationPriority {
    if (isCritical && score >= 70) {
      return "must_negotiate";
    }

    if (score >= 75) {
      return "must_negotiate";
    }

    if (score >= 55) {
      return "should_negotiate";
    }

    if (score >= 35) {
      return "acceptable_with_conditions";
    }

    return "acceptable";
  }

  /**
   * Calculate overall escalation level based on clause priorities
   */
  calculateEscalationLevel(clauses: Array<{ priority?: NegotiationPriority; isCritical?: boolean }>): {
    escalationLevel: "none" | "recommended_counsel_review" | "mandatory_counsel_review";
    reason: string;
  } {
    const mustNegotiate = clauses.filter((c) => c.priority === "must_negotiate").length;
    const critical = clauses.filter((c) => c.isCritical).length;

    if (critical >= 3 || mustNegotiate >= 4) {
      return {
        escalationLevel: "mandatory_counsel_review",
        reason: `Contract contains ${critical} critical issues and ${mustNegotiate} must-negotiate clauses. Legal counsel review is mandatory.`,
      };
    }

    if (critical >= 1 || mustNegotiate >= 2) {
      return {
        escalationLevel: "recommended_counsel_review",
        reason: `Contract contains ${critical} critical issues and ${mustNegotiate} must-negotiate clauses. Legal counsel review is recommended.`,
      };
    }

    return {
      escalationLevel: "none",
      reason: "No critical issues identified. Standard business review is sufficient.",
    };
  }
}

// Export singleton instance
export const negotiationPrioritizer = new NegotiationPrioritizer();
