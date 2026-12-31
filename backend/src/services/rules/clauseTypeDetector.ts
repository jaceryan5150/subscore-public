/**
 * Clause Type Detector
 * Pattern-based rules for detecting clause types without LLM
 * Used as fallback or to validate/augment LLM classifications
 */

import type { ClauseType } from "@subscore/common";

export interface ClauseTypeHint {
  clauseType: ClauseType;
  subType?: string;
  confidence: number;
  matchedPatterns: string[];
}

export class ClauseTypeDetector {
  /**
   * Detect clause type using pattern matching
   * Returns best guess with confidence score
   */
  detectClauseType(text: string, heading?: string): ClauseTypeHint | null {
    const lowerText = text.toLowerCase();
    const lowerHeading = heading?.toLowerCase() || "";

    // Combine text and heading for matching
    const combinedText = `${lowerHeading} ${lowerText}`;

    // Check patterns for each clause type
    const hints: ClauseTypeHint[] = [];

    // Indemnity patterns
    const indemnityHint = this.checkIndemnity(combinedText);
    if (indemnityHint) hints.push(indemnityHint);

    // Payment patterns
    const paymentHint = this.checkPayment(combinedText);
    if (paymentHint) hints.push(paymentHint);

    // Scope of work patterns
    const scopeHint = this.checkScopeOfWork(combinedText);
    if (scopeHint) hints.push(scopeHint);

    // Schedule patterns
    const scheduleHint = this.checkSchedule(combinedText);
    if (scheduleHint) hints.push(scheduleHint);

    // Liquidated damages patterns
    const ldHint = this.checkLiquidatedDamages(combinedText);
    if (ldHint) hints.push(ldHint);

    // Termination patterns
    const terminationHint = this.checkTermination(combinedText);
    if (terminationHint) hints.push(terminationHint);

    // Dispute resolution patterns
    const disputeHint = this.checkDisputeResolution(combinedText);
    if (disputeHint) hints.push(disputeHint);

    // Insurance patterns
    const insuranceHint = this.checkInsurance(combinedText);
    if (insuranceHint) hints.push(insuranceHint);

    // Warranty patterns
    const warrantyHint = this.checkWarranty(combinedText);
    if (warrantyHint) hints.push(warrantyHint);

    // Change orders patterns
    const changeOrderHint = this.checkChangeOrders(combinedText);
    if (changeOrderHint) hints.push(changeOrderHint);

    // Safety patterns
    const safetyHint = this.checkSafety(combinedText);
    if (safetyHint) hints.push(safetyHint);

    // Confidentiality patterns
    const confidentialityHint = this.checkConfidentiality(combinedText);
    if (confidentialityHint) hints.push(confidentialityHint);

    // Return hint with highest confidence
    if (hints.length === 0) {
      return null;
    }

    hints.sort((a, b) => b.confidence - a.confidence);
    return hints[0];
  }

  private checkIndemnity(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bindemni(fy|fication|ty)\b/,
      /\bhold\s+harmless\b/,
      /\bdefend.*against.*claims?\b/,
      /\bprotect.*from.*liability\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    // Check for sub-types
    let subType: string | undefined;
    if (/\bto\s+the\s+fullest\s+extent\b|\bsolely\s+caused\s+by\b/.test(text)) {
      subType = "broad_indemnity";
    } else if (/\bcomparative\s+(fault|negligence)\b/.test(text)) {
      subType = "comparative_indemnity";
    }

    return {
      clauseType: "indemnity",
      subType,
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkPayment(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bpayment\s+(terms?|schedule|conditions?)\b/,
      /\bretainage\b/,
      /\bprogress\s+payment/,
      /\bcontract\s+price\b/,
      /\binvoic(e|ing)\b/,
      /\bpay\s+(if|when)\s+paid\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    // Check for sub-types
    let subType: string | undefined;
    if (/\bpay\s+if\s+paid\b/.test(text)) {
      subType = "pay_if_paid";
    } else if (/\bpay\s+when\s+paid\b/.test(text)) {
      subType = "pay_when_paid";
    } else if (/\bretainage\b/.test(text)) {
      subType = "retainage";
    } else if (/\bprogress\s+payment/.test(text)) {
      subType = "progress_payment";
    }

    return {
      clauseType: "payment",
      subType,
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkScopeOfWork(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bscope\s+of\s+work\b/,
      /\bwork\s+to\s+be\s+performed\b/,
      /\bsubcontractor\s+shall\s+(furnish|provide|complete)\b/,
      /\blabor.*materials.*equipment\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    return {
      clauseType: "scope_of_work",
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkSchedule(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bschedule\b.*\b(completion|milestone|deadline)\b/,
      /\btime\s+is\s+of\s+the\s+essence\b/,
      /\bsubstantial(ly)?\s+complete/,
      /\bdays?\s+(from|after|within)\b/,
      /\bcommencement\s+date\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    let subType: string | undefined;
    if (/\btime\s+is\s+of\s+the\s+essence\b/.test(text)) {
      subType = "time_is_essence";
    }

    return {
      clauseType: "schedule",
      subType,
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkLiquidatedDamages(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bliquidated\s+damages?\b/,
      /\b\$?\d+\s+per\s+day\b/,
      /\bdelay\s+damages?\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    let subType: string | undefined;
    if (/\bper\s+day\b/.test(text)) {
      subType = "daily_rate";
    }

    return {
      clauseType: "liquidated_damages",
      subType,
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkTermination(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bterminat(e|ion)\b/,
      /\bcancel(lation)?\b/,
      /\bfor\s+cause\b/,
      /\bfor\s+convenience\b/,
      /\bwritten\s+notice.*termin/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    let subType: string | undefined;
    if (/\bfor\s+cause\b/.test(text)) {
      subType = "for_cause";
    } else if (/\bfor\s+convenience\b/.test(text)) {
      subType = "for_convenience";
    }

    return {
      clauseType: "termination",
      subType,
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkDisputeResolution(text: string): ClauseTypeHint | null {
    const patterns = [
      /\b(arbitration|mediation)\b/,
      /\bdispute\s+resolution\b/,
      /\blitigation\b/,
      /\bbinding\s+arbitration\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    let subType: string | undefined;
    if (/\bmediation\b/.test(text)) {
      subType = "mediation";
    } else if (/\barbitration\b/.test(text)) {
      subType = "arbitration";
    }

    return {
      clauseType: "dispute_resolution",
      subType,
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkInsurance(text: string): ClauseTypeHint | null {
    const patterns = [
      /\binsurance\b/,
      /\b(general\s+)?liability\s+(insurance|coverage)\b/,
      /\bcertificate\s+of\s+insurance\b/,
      /\bcoverage\s+(limits?|amounts?)\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    return {
      clauseType: "insurance",
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkWarranty(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bwarrant(y|ies)\b/,
      /\bdefect(s|ive)?\b/,
      /\bworkmanlike\s+manner\b/,
      /\bcorrect.*defects?\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    return {
      clauseType: "warranty",
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkChangeOrders(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bchange\s+order(s)?\b/,
      /\bmodification(s)?\s+to\s+(the\s+)?(scope|work|contract)\b/,
      /\bwritten\s+change\b/,
      /\badditional\s+(work|compensation)\b.*change/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    return {
      clauseType: "change_orders",
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkSafety(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bsafety\b/,
      /\bosha\b/,
      /\bsite\s+(safety|conditions)\b/,
      /\baccident\s+prevention\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    return {
      clauseType: "safety",
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }

  private checkConfidentiality(text: string): ClauseTypeHint | null {
    const patterns = [
      /\bconfidential(ity)?\b/,
      /\bnon-disclosure\b/,
      /\bproprietary\s+information\b/,
      /\btrade\s+secrets?\b/,
    ];

    const matchedPatterns = patterns.filter((p) => p.test(text)).map((p) => p.source);
    if (matchedPatterns.length === 0) return null;

    return {
      clauseType: "confidentiality",
      confidence: Math.min(matchedPatterns.length * 0.3, 0.9),
      matchedPatterns,
    };
  }
}

// Export singleton instance
export const clauseTypeDetector = new ClauseTypeDetector();
