/**
 * Parameter-Based Risk Scorer
 * Accord Project Ergo-inspired quantitative risk calculation from extracted parameters
 *
 * This provides deterministic, explainable risk scores based on specific clause values
 * rather than relying solely on LLM assessment
 */

import type { RiskLevel, ClauseType } from "@subscore/common";
import type {
  ClauseParameters,
  IndemnityParameters,
  PaymentParameters,
  LiquidatedDamagesParameters,
  ScheduleParameters,
  TerminationParameters,
  InsuranceParameters,
  WarrantyParameters,
  MonetaryAmount,
} from "@subscore/common";

// ========================================
// Risk Score Result Type
// ========================================

export interface ParameterRiskResult {
  riskScore: number; // 0-100
  riskLevel: RiskLevel;
  riskFactors: RiskFactor[];
  financialExposure?: MonetaryAmount;
  recommendations: string[];
}

export interface RiskFactor {
  parameter: string;
  actualValue: string | number;
  benchmarkValue: string | number;
  deviation: "favorable" | "typical" | "aggressive" | "severe";
  riskContribution: number; // Points added to risk score
  explanation: string;
}

// ========================================
// Benchmark Data (Industry Standards)
// ========================================

const BENCHMARKS = {
  payment: {
    paymentTermDays: { typical: 30, aggressive: 45, favorable: 21 },
    retainagePercentage: { typical: 10, aggressive: 15, favorable: 5 },
  },
  liquidatedDamages: {
    capPercentage: { typical: 10, aggressive: 20, favorable: 5 },
    capDays: { typical: 30, aggressive: 60, favorable: 14 },
    dailyRatePerMillion: { typical: 1500, aggressive: 3000, favorable: 500 }, // Per $1M contract
  },
  warranty: {
    warrantyMonths: { typical: 12, aggressive: 24, favorable: 6 },
    defectCorrectionDays: { typical: 30, aggressive: 7, favorable: 60 },
  },
  termination: {
    curePeriodDays: { typical: 7, aggressive: 3, favorable: 14 },
    noticePeriodDays: { typical: 30, aggressive: 7, favorable: 60 },
  },
  insurance: {
    glPerOccurrence: { minimum: 1000000, typical: 2000000, high: 5000000 },
    glAggregate: { minimum: 2000000, typical: 4000000, high: 10000000 },
  },
};

// ========================================
// Main Risk Scoring Functions
// ========================================

/**
 * Calculate risk score from extracted parameters
 */
export function calculateParameterRisk(
  clauseType: ClauseType,
  parameters: ClauseParameters | undefined,
  contractValue?: number,
): ParameterRiskResult {
  if (!parameters) {
    return {
      riskScore: 50, // Neutral when no parameters extracted
      riskLevel: "medium",
      riskFactors: [],
      recommendations: [
        "Unable to extract specific parameters for detailed risk analysis",
      ],
    };
  }

  switch (parameters.type) {
    case "indemnity":
      return scoreIndemnityRisk(parameters.data, contractValue);
    case "payment":
      return scorePaymentRisk(parameters.data, contractValue);
    case "liquidated_damages":
      return scoreLiquidatedDamagesRisk(parameters.data, contractValue);
    case "termination":
      return scoreTerminationRisk(parameters.data);
    case "insurance":
      return scoreInsuranceRisk(parameters.data, contractValue);
    case "warranty":
      return scoreWarrantyRisk(parameters.data);
    case "schedule":
      return scoreScheduleRisk(parameters.data);
    default:
      return {
        riskScore: 50,
        riskLevel: "medium",
        riskFactors: [],
        recommendations: [],
      };
  }
}

// ========================================
// Clause-Specific Risk Scorers
// ========================================

function scoreIndemnityRisk(
  params: IndemnityParameters,
  _contractValue?: number,
): ParameterRiskResult {
  const factors: RiskFactor[] = [];
  let baseScore = 40; // Start at medium-low

  // Indemnity scope scoring
  if (params.indemnityScope) {
    switch (params.indemnityScope) {
      case "broad":
        factors.push({
          parameter: "indemnityScope",
          actualValue: "broad",
          benchmarkValue: "limited",
          deviation: "severe",
          riskContribution: 30,
          explanation:
            "Broad form indemnity shifts maximum liability to subcontractor",
        });
        baseScore += 30;
        break;
      case "intermediate":
        factors.push({
          parameter: "indemnityScope",
          actualValue: "intermediate",
          benchmarkValue: "limited",
          deviation: "aggressive",
          riskContribution: 15,
          explanation:
            "Comparative indemnity allocates risk based on fault proportion",
        });
        baseScore += 15;
        break;
      case "limited":
        factors.push({
          parameter: "indemnityScope",
          actualValue: "limited",
          benchmarkValue: "limited",
          deviation: "typical",
          riskContribution: 0,
          explanation:
            "Limited indemnity covers only subcontractor's own negligence",
        });
        break;
      case "mutual":
        factors.push({
          parameter: "indemnityScope",
          actualValue: "mutual",
          benchmarkValue: "limited",
          deviation: "favorable",
          riskContribution: -10,
          explanation: "Mutual indemnity provides balanced risk allocation",
        });
        baseScore -= 10;
        break;
    }
  }

  // Sole negligence coverage (very risky, often unenforceable)
  if (params.coversSoleNegligence) {
    factors.push({
      parameter: "coversSoleNegligence",
      actualValue: "Yes",
      benchmarkValue: "No",
      deviation: "severe",
      riskContribution: 25,
      explanation:
        "Covering indemnitee's sole negligence is extremely broad and may be unenforceable in many jurisdictions",
    });
    baseScore += 25;
  }

  // Cap analysis
  if (params.hasCap && params.capAmount) {
    factors.push({
      parameter: "hasCap",
      actualValue: `$${params.capAmount.value.toLocaleString()}`,
      benchmarkValue: "No cap",
      deviation: "favorable",
      riskContribution: -15,
      explanation: "Liability cap limits maximum exposure",
    });
    baseScore -= 15;
  } else if (!params.hasCap && params.indemnityScope !== "limited") {
    factors.push({
      parameter: "hasCap",
      actualValue: "No cap",
      benchmarkValue: "Should have cap",
      deviation: "aggressive",
      riskContribution: 10,
      explanation: "Uncapped indemnity creates unlimited liability exposure",
    });
    baseScore += 10;
  }

  // Defense obligation
  if (params.requiresDefense) {
    factors.push({
      parameter: "requiresDefense",
      actualValue: "Yes",
      benchmarkValue: "Optional",
      deviation: "aggressive",
      riskContribution: 10,
      explanation:
        "Defense obligation requires actively defending claims, not just indemnifying",
    });
    baseScore += 10;
  }

  const riskScore = Math.max(0, Math.min(100, baseScore));

  return {
    riskScore,
    riskLevel: getRiskLevel(riskScore),
    riskFactors: factors,
    recommendations: generateIndemnityRecommendations(params, factors),
  };
}

function scorePaymentRisk(
  params: PaymentParameters,
  contractValue?: number,
): ParameterRiskResult {
  const factors: RiskFactor[] = [];
  let baseScore = 30;

  // Pay-if-paid (most risky payment condition)
  if (params.payIfPaid) {
    factors.push({
      parameter: "payIfPaid",
      actualValue: "Yes",
      benchmarkValue: "No",
      deviation: "severe",
      riskContribution: 35,
      explanation:
        "Pay-if-paid clause makes payment contingent on owner payment - highest cash flow risk",
    });
    baseScore += 35;
  } else if (params.payWhenPaid) {
    factors.push({
      parameter: "payWhenPaid",
      actualValue: "Yes",
      benchmarkValue: "No",
      deviation: "aggressive",
      riskContribution: 15,
      explanation:
        "Pay-when-paid affects timing but not entitlement to payment",
    });
    baseScore += 15;
  }

  // Payment terms
  if (params.paymentTermDays) {
    const benchmark = BENCHMARKS.payment.paymentTermDays;
    if (params.paymentTermDays > benchmark.aggressive) {
      factors.push({
        parameter: "paymentTermDays",
        actualValue: params.paymentTermDays,
        benchmarkValue: benchmark.typical,
        deviation: "aggressive",
        riskContribution: 15,
        explanation: `Payment terms of ${params.paymentTermDays} days exceed industry standard of ${benchmark.typical} days`,
      });
      baseScore += 15;
    } else if (params.paymentTermDays < benchmark.favorable) {
      factors.push({
        parameter: "paymentTermDays",
        actualValue: params.paymentTermDays,
        benchmarkValue: benchmark.typical,
        deviation: "favorable",
        riskContribution: -10,
        explanation: `Favorable payment terms of ${params.paymentTermDays} days`,
      });
      baseScore -= 10;
    }
  }

  // Retainage
  if (params.hasRetainage && params.retainagePercentage) {
    const benchmark = BENCHMARKS.payment.retainagePercentage;
    if (params.retainagePercentage.value > benchmark.aggressive) {
      factors.push({
        parameter: "retainagePercentage",
        actualValue: `${params.retainagePercentage.value}%`,
        benchmarkValue: `${benchmark.typical}%`,
        deviation: "aggressive",
        riskContribution: 10,
        explanation: `Retainage of ${params.retainagePercentage.value}% exceeds typical ${benchmark.typical}%`,
      });
      baseScore += 10;
    }
  }

  // Calculate financial exposure
  let financialExposure: MonetaryAmount | undefined;
  if (contractValue && params.paymentTermDays) {
    // Estimate cash flow exposure: (contract value / project months) * (payment terms / 30)
    const monthlyBurn = contractValue / 12; // Assume 12-month project
    const exposure = monthlyBurn * (params.paymentTermDays / 30);
    financialExposure = { value: exposure, currency: "USD" };
  }

  const riskScore = Math.max(0, Math.min(100, baseScore));

  return {
    riskScore,
    riskLevel: getRiskLevel(riskScore),
    riskFactors: factors,
    financialExposure,
    recommendations: generatePaymentRecommendations(params, factors),
  };
}

function scoreLiquidatedDamagesRisk(
  params: LiquidatedDamagesParameters,
  contractValue?: number,
): ParameterRiskResult {
  const factors: RiskFactor[] = [];
  let baseScore = 40;

  // Daily rate analysis
  if (params.dailyRate && contractValue) {
    const ratePerMillion = (params.dailyRate.value / contractValue) * 1000000;
    const benchmark = BENCHMARKS.liquidatedDamages.dailyRatePerMillion;

    if (ratePerMillion > benchmark.aggressive) {
      factors.push({
        parameter: "dailyRate",
        actualValue: `$${params.dailyRate.value.toLocaleString()}/day`,
        benchmarkValue: `$${Math.round((benchmark.typical * contractValue) / 1000000).toLocaleString()}/day`,
        deviation: "severe",
        riskContribution: 25,
        explanation: `Daily LD rate is ${(ratePerMillion / benchmark.typical).toFixed(1)}x the typical rate`,
      });
      baseScore += 25;
    } else if (ratePerMillion > benchmark.typical) {
      factors.push({
        parameter: "dailyRate",
        actualValue: `$${params.dailyRate.value.toLocaleString()}/day`,
        benchmarkValue: `$${Math.round((benchmark.typical * contractValue) / 1000000).toLocaleString()}/day`,
        deviation: "aggressive",
        riskContribution: 15,
        explanation: "Daily LD rate is above industry typical",
      });
      baseScore += 15;
    }
  }

  // Cap analysis
  if (!params.hasCap) {
    factors.push({
      parameter: "hasCap",
      actualValue: "No cap",
      benchmarkValue: "10% of contract",
      deviation: "severe",
      riskContribution: 30,
      explanation: "No cap on liquidated damages creates unlimited exposure",
    });
    baseScore += 30;
  } else if (params.capPercentage) {
    const benchmark = BENCHMARKS.liquidatedDamages.capPercentage;
    if (params.capPercentage.value > benchmark.aggressive) {
      factors.push({
        parameter: "capPercentage",
        actualValue: `${params.capPercentage.value}%`,
        benchmarkValue: `${benchmark.typical}%`,
        deviation: "aggressive",
        riskContribution: 15,
        explanation: `LD cap of ${params.capPercentage.value}% exceeds typical ${benchmark.typical}%`,
      });
      baseScore += 15;
    } else if (params.capPercentage.value <= benchmark.favorable) {
      factors.push({
        parameter: "capPercentage",
        actualValue: `${params.capPercentage.value}%`,
        benchmarkValue: `${benchmark.typical}%`,
        deviation: "favorable",
        riskContribution: -10,
        explanation: `Favorable LD cap of ${params.capPercentage.value}%`,
      });
      baseScore -= 10;
    }
  }

  // Exclusions (reduce risk)
  if (params.excludesForceMajeure) {
    factors.push({
      parameter: "excludesForceMajeure",
      actualValue: "Yes",
      benchmarkValue: "Yes",
      deviation: "favorable",
      riskContribution: -5,
      explanation: "Force majeure delays are excluded from LDs",
    });
    baseScore -= 5;
  }

  if (params.excludesOwnerCausedDelays) {
    factors.push({
      parameter: "excludesOwnerCausedDelays",
      actualValue: "Yes",
      benchmarkValue: "Yes",
      deviation: "favorable",
      riskContribution: -5,
      explanation: "Owner-caused delays are excluded from LDs",
    });
    baseScore -= 5;
  }

  // Bonus provision (positive)
  if (params.hasEarlyCompletionBonus) {
    factors.push({
      parameter: "hasEarlyCompletionBonus",
      actualValue: "Yes",
      benchmarkValue: "No",
      deviation: "favorable",
      riskContribution: -10,
      explanation: "Early completion bonus provides upside opportunity",
    });
    baseScore -= 10;
  }

  // Calculate financial exposure
  let financialExposure: MonetaryAmount | undefined;
  if (contractValue && params.capPercentage) {
    financialExposure = {
      value: contractValue * (params.capPercentage.value / 100),
      currency: "USD",
    };
  } else if (params.capAmount) {
    financialExposure = params.capAmount;
  }

  const riskScore = Math.max(0, Math.min(100, baseScore));

  return {
    riskScore,
    riskLevel: getRiskLevel(riskScore),
    riskFactors: factors,
    financialExposure,
    recommendations: generateLDRecommendations(params, factors),
  };
}

function scoreTerminationRisk(
  params: TerminationParameters,
): ParameterRiskResult {
  const factors: RiskFactor[] = [];
  let baseScore = 30;

  // Termination for convenience (risky if no compensation)
  if (params.terminationForConvenience) {
    factors.push({
      parameter: "terminationForConvenience",
      actualValue: "Yes",
      benchmarkValue: "Limited",
      deviation: "aggressive",
      riskContribution: 15,
      explanation: "Contractor can terminate without cause",
    });
    baseScore += 15;
  }

  // Cure period
  if (params.curePeriod) {
    const benchmark = BENCHMARKS.termination.curePeriodDays;
    if (params.curePeriod.value < benchmark.aggressive) {
      factors.push({
        parameter: "curePeriod",
        actualValue: `${params.curePeriod.value} days`,
        benchmarkValue: `${benchmark.typical} days`,
        deviation: "severe",
        riskContribution: 20,
        explanation: `Very short cure period of ${params.curePeriod.value} days may not allow adequate time to remedy issues`,
      });
      baseScore += 20;
    } else if (params.curePeriod.value < benchmark.typical) {
      factors.push({
        parameter: "curePeriod",
        actualValue: `${params.curePeriod.value} days`,
        benchmarkValue: `${benchmark.typical} days`,
        deviation: "aggressive",
        riskContribution: 10,
        explanation: `Short cure period of ${params.curePeriod.value} days`,
      });
      baseScore += 10;
    }
  }

  // Subcontractor termination rights (positive)
  if (params.subcontractorCanTerminate) {
    factors.push({
      parameter: "subcontractorCanTerminate",
      actualValue: "Yes",
      benchmarkValue: "No",
      deviation: "favorable",
      riskContribution: -15,
      explanation: "Subcontractor has reciprocal termination rights",
    });
    baseScore -= 15;
  }

  const riskScore = Math.max(0, Math.min(100, baseScore));

  return {
    riskScore,
    riskLevel: getRiskLevel(riskScore),
    riskFactors: factors,
    recommendations: generateTerminationRecommendations(params, factors),
  };
}

function scoreInsuranceRisk(
  params: InsuranceParameters,
  _contractValue?: number,
): ParameterRiskResult {
  const factors: RiskFactor[] = [];
  let baseScore = 30;

  // GL per occurrence
  if (params.glPerOccurrence) {
    const benchmark = BENCHMARKS.insurance.glPerOccurrence;
    if (params.glPerOccurrence.value > benchmark.high) {
      factors.push({
        parameter: "glPerOccurrence",
        actualValue: `$${(params.glPerOccurrence.value / 1000000).toFixed(1)}M`,
        benchmarkValue: `$${(benchmark.typical / 1000000).toFixed(1)}M`,
        deviation: "aggressive",
        riskContribution: 10,
        explanation:
          "GL requirement exceeds standard limits - may increase insurance costs",
      });
      baseScore += 10;
    } else if (params.glPerOccurrence.value < benchmark.minimum) {
      factors.push({
        parameter: "glPerOccurrence",
        actualValue: `$${(params.glPerOccurrence.value / 1000000).toFixed(1)}M`,
        benchmarkValue: `$${(benchmark.minimum / 1000000).toFixed(1)}M`,
        deviation: "favorable",
        riskContribution: -5,
        explanation: "Low GL requirement may be insufficient for project size",
      });
      baseScore -= 5;
    }
  }

  // Additional insured (increases cost/complexity)
  if (params.additionalInsuredRequired) {
    factors.push({
      parameter: "additionalInsuredRequired",
      actualValue: "Yes",
      benchmarkValue: "Standard",
      deviation: "typical",
      riskContribution: 5,
      explanation:
        "Additional insured requirement is standard but adds administrative burden",
    });
    baseScore += 5;
  }

  // Waiver of subrogation
  if (params.waiverOfSubrogation) {
    factors.push({
      parameter: "waiverOfSubrogation",
      actualValue: "Yes",
      benchmarkValue: "Typical",
      deviation: "typical",
      riskContribution: 0,
      explanation: "Waiver of subrogation is standard practice",
    });
  }

  const riskScore = Math.max(0, Math.min(100, baseScore));

  return {
    riskScore,
    riskLevel: getRiskLevel(riskScore),
    riskFactors: factors,
    recommendations: generateInsuranceRecommendations(params, factors),
  };
}

function scoreWarrantyRisk(params: WarrantyParameters): ParameterRiskResult {
  const factors: RiskFactor[] = [];
  let baseScore = 30;

  // Warranty period
  if (params.warrantyPeriod) {
    const monthsValue =
      params.warrantyPeriod.unit === "years"
        ? params.warrantyPeriod.value * 12
        : params.warrantyPeriod.value;
    const benchmark = BENCHMARKS.warranty.warrantyMonths;

    if (monthsValue > benchmark.aggressive) {
      factors.push({
        parameter: "warrantyPeriod",
        actualValue: `${params.warrantyPeriod.value} ${params.warrantyPeriod.unit}`,
        benchmarkValue: `${benchmark.typical} months`,
        deviation: "aggressive",
        riskContribution: 20,
        explanation: `Extended warranty of ${monthsValue} months exceeds standard ${benchmark.typical} months`,
      });
      baseScore += 20;
    } else if (monthsValue > benchmark.typical) {
      factors.push({
        parameter: "warrantyPeriod",
        actualValue: `${params.warrantyPeriod.value} ${params.warrantyPeriod.unit}`,
        benchmarkValue: `${benchmark.typical} months`,
        deviation: "aggressive",
        riskContribution: 10,
        explanation: `Warranty period of ${monthsValue} months is above standard`,
      });
      baseScore += 10;
    }
  }

  // Defect correction period
  if (params.defectCorrectionPeriod) {
    const benchmark = BENCHMARKS.warranty.defectCorrectionDays;
    if (params.defectCorrectionPeriod.value < benchmark.aggressive) {
      factors.push({
        parameter: "defectCorrectionPeriod",
        actualValue: `${params.defectCorrectionPeriod.value} days`,
        benchmarkValue: `${benchmark.typical} days`,
        deviation: "aggressive",
        riskContribution: 15,
        explanation: `Very short ${params.defectCorrectionPeriod.value}-day correction period may be impractical`,
      });
      baseScore += 15;
    }
  }

  const riskScore = Math.max(0, Math.min(100, baseScore));

  return {
    riskScore,
    riskLevel: getRiskLevel(riskScore),
    riskFactors: factors,
    recommendations: generateWarrantyRecommendations(params, factors),
  };
}

function scoreScheduleRisk(params: ScheduleParameters): ParameterRiskResult {
  const factors: RiskFactor[] = [];
  let baseScore = 30;

  // Time is of the essence
  if (params.timeIsOfEssence) {
    factors.push({
      parameter: "timeIsOfEssence",
      actualValue: "Yes",
      benchmarkValue: "No",
      deviation: "aggressive",
      riskContribution: 20,
      explanation:
        "Time is of the essence clause elevates schedule compliance to fundamental term",
    });
    baseScore += 20;
  }

  // Float ownership
  if (params.floatOwnership === "owner") {
    factors.push({
      parameter: "floatOwnership",
      actualValue: "owner",
      benchmarkValue: "shared/project",
      deviation: "aggressive",
      riskContribution: 15,
      explanation: "Owner ownership of float reduces scheduling flexibility",
    });
    baseScore += 15;
  } else if (params.floatOwnership === "contractor") {
    factors.push({
      parameter: "floatOwnership",
      actualValue: "contractor",
      benchmarkValue: "shared/project",
      deviation: "favorable",
      riskContribution: -10,
      explanation:
        "Contractor ownership of float provides scheduling flexibility",
    });
    baseScore -= 10;
  }

  // Delay notice requirements
  if (params.delayNoticeRequired && params.delayNoticePeriod) {
    if (params.delayNoticePeriod.value <= 2) {
      factors.push({
        parameter: "delayNoticePeriod",
        actualValue: `${params.delayNoticePeriod.value} days`,
        benchmarkValue: "5-7 days",
        deviation: "aggressive",
        riskContribution: 10,
        explanation:
          "Very short delay notice period may result in waived claims",
      });
      baseScore += 10;
    }
  }

  const riskScore = Math.max(0, Math.min(100, baseScore));

  return {
    riskScore,
    riskLevel: getRiskLevel(riskScore),
    riskFactors: factors,
    recommendations: generateScheduleRecommendations(params, factors),
  };
}

// ========================================
// Helper Functions
// ========================================

function getRiskLevel(score: number): RiskLevel {
  if (score <= 33) return "low";
  if (score <= 66) return "medium";
  return "high";
}

function generateIndemnityRecommendations(
  params: IndemnityParameters,
  _factors: RiskFactor[],
): string[] {
  const recs: string[] = [];
  if (params.indemnityScope === "broad" || params.coversSoleNegligence) {
    recs.push(
      "Negotiate to limit indemnity to subcontractor's proportionate fault",
    );
  }
  if (!params.hasCap) {
    recs.push(
      "Request an indemnity cap tied to contract value or insurance limits",
    );
  }
  if (params.coversSoleNegligence) {
    recs.push(
      "Warning: Sole negligence coverage may be unenforceable in your jurisdiction",
    );
  }
  return recs;
}

function generatePaymentRecommendations(
  params: PaymentParameters,
  _factors: RiskFactor[],
): string[] {
  const recs: string[] = [];
  if (params.payIfPaid) {
    recs.push(
      "Pay-if-paid creates significant cash flow risk - request conversion to pay-when-paid",
    );
  }
  if (params.paymentTermDays && params.paymentTermDays > 30) {
    recs.push(
      `Negotiate payment terms from ${params.paymentTermDays} to 30 days`,
    );
  }
  if (params.retainagePercentage && params.retainagePercentage.value > 10) {
    recs.push("Request reduction of retainage to industry standard 10%");
  }
  return recs;
}

function generateLDRecommendations(
  params: LiquidatedDamagesParameters,
  _factors: RiskFactor[],
): string[] {
  const recs: string[] = [];
  if (!params.hasCap) {
    recs.push("Request an LD cap of 10% of contract value or 30 days maximum");
  }
  if (!params.excludesForceMajeure) {
    recs.push("Request force majeure exclusion from liquidated damages");
  }
  if (!params.excludesOwnerCausedDelays) {
    recs.push("Request exclusion of owner-caused delays from LD assessment");
  }
  if (
    params.hasEarlyCompletionBonus === false ||
    params.hasEarlyCompletionBonus === undefined
  ) {
    recs.push(
      "Consider requesting early completion bonus to balance LD exposure",
    );
  }
  return recs;
}

function generateTerminationRecommendations(
  params: TerminationParameters,
  _factors: RiskFactor[],
): string[] {
  const recs: string[] = [];
  if (params.curePeriod && params.curePeriod.value < 7) {
    recs.push(
      `Request extension of cure period from ${params.curePeriod.value} to at least 7 days`,
    );
  }
  if (!params.subcontractorCanTerminate) {
    recs.push("Request reciprocal termination rights for non-payment");
  }
  return recs;
}

function generateInsuranceRecommendations(
  params: InsuranceParameters,
  _factors: RiskFactor[],
): string[] {
  const recs: string[] = [];
  if (params.glPerOccurrence && params.glPerOccurrence.value > 5000000) {
    recs.push(
      "High GL requirements may require umbrella policy - factor into bid",
    );
  }
  return recs;
}

function generateWarrantyRecommendations(
  params: WarrantyParameters,
  _factors: RiskFactor[],
): string[] {
  const recs: string[] = [];
  if (params.warrantyPeriod) {
    const months =
      params.warrantyPeriod.unit === "years"
        ? params.warrantyPeriod.value * 12
        : params.warrantyPeriod.value;
    if (months > 12) {
      recs.push(
        `Request reduction of warranty from ${months} months to standard 12 months`,
      );
    }
  }
  return recs;
}

function generateScheduleRecommendations(
  params: ScheduleParameters,
  _factors: RiskFactor[],
): string[] {
  const recs: string[] = [];
  if (params.timeIsOfEssence) {
    recs.push(
      "Time is of the essence clause requires strict schedule adherence - build in contingency",
    );
  }
  if (params.floatOwnership === "owner") {
    recs.push("Request shared float ownership or project float approach");
  }
  return recs;
}

// ========================================
// Export
// ========================================

export const parameterRiskScorer = {
  calculateParameterRisk,
  scoreIndemnityRisk,
  scorePaymentRisk,
  scoreLiquidatedDamagesRisk,
  scoreTerminationRisk,
  scoreInsuranceRisk,
  scoreWarrantyRisk,
  scoreScheduleRisk,
};
