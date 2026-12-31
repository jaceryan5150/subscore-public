/**
 * SUBSCORE APP - Clause Parameters
 * Accord Project-inspired structured parameter extraction for contract clauses
 *
 * These types define the specific data points that can be extracted from each
 * clause type, enabling quantitative risk analysis rather than just classification.
 */

// ========================================
// Base Types for Parameters
// ========================================

export interface MonetaryAmount {
  value: number;
  currency: "USD" | "CAD" | "EUR" | "GBP" | string;
  raw?: string; // Original text, e.g., "$1,000,000"
}

export interface Duration {
  value: number;
  unit: "days" | "weeks" | "months" | "years" | "business_days";
  raw?: string; // Original text, e.g., "thirty (30) days"
}

export interface Percentage {
  value: number; // 0-100
  raw?: string; // Original text, e.g., "ten percent (10%)"
}

export interface Party {
  role: "contractor" | "subcontractor" | "owner" | "architect" | "other";
  name?: string;
}

// ========================================
// Indemnity Clause Parameters
// ========================================

export interface IndemnityParameters {
  // Scope of indemnity
  indemnityScope: "broad" | "intermediate" | "limited" | "mutual";

  // Who indemnifies whom
  indemnifyingParty?: Party;
  indemnifiedParties?: Party[];

  // Covered claims
  coversNegligence?: boolean; // Covers indemnitee's own negligence
  coversSoleNegligence?: boolean; // Covers indemnitee's SOLE negligence (very broad)
  coversThirdPartyClaims?: boolean;
  coversPropertyDamage?: boolean;
  coversBodilyInjury?: boolean;

  // Limitations
  hasCap?: boolean;
  capAmount?: MonetaryAmount;
  capPercentage?: Percentage; // Cap as % of contract value

  // Exclusions
  excludesForceMajeure?: boolean;
  excludesOwnerCausedDelays?: boolean;
  excludesDesignDefects?: boolean;

  // Defense obligations
  requiresDefense?: boolean; // Must defend, not just indemnify

  // Survival
  survivalPeriod?: Duration;
}

// ========================================
// Payment Clause Parameters
// ========================================

export interface PaymentParameters {
  // Payment type
  paymentType:
    | "lump_sum"
    | "unit_price"
    | "cost_plus"
    | "time_and_materials"
    | "hybrid";

  // Contingency conditions
  payIfPaid?: boolean; // Payment contingent on owner payment
  payWhenPaid?: boolean; // Payment timing tied to owner payment
  contingencyPeriod?: Duration; // How long to wait for owner payment

  // Payment timing
  invoicingFrequency?: "weekly" | "biweekly" | "monthly" | "milestone";
  paymentTermDays?: number; // Days after invoice to pay

  // Retainage
  hasRetainage?: boolean;
  retainagePercentage?: Percentage;
  retainageReleaseTrigger?:
    | "substantial_completion"
    | "final_completion"
    | "warranty_expiration";

  // Progress payments
  hasProgressPayments?: boolean;
  progressPaymentPercentage?: Percentage; // % of work completed

  // Penalties
  latePaymentInterestRate?: Percentage; // Per annum

  // Mobilization
  hasMobilizationPayment?: boolean;
  mobilizationAmount?: MonetaryAmount;
  mobilizationPercentage?: Percentage;
}

// ========================================
// Liquidated Damages Parameters
// ========================================

export interface LiquidatedDamagesParameters {
  // Rate structure
  rateType: "daily" | "weekly" | "monthly" | "milestone" | "percentage";

  // Rate amounts
  dailyRate?: MonetaryAmount;
  weeklyRate?: MonetaryAmount;
  ratePercentage?: Percentage; // % of contract value per period

  // Caps
  hasCap?: boolean;
  capAmount?: MonetaryAmount;
  capPercentage?: Percentage; // Max % of contract value
  capDays?: number; // Max days of LDs

  // Trigger conditions
  triggeredBy?: ("substantial_completion" | "final_completion" | "milestone")[];
  gracePeriod?: Duration;

  // Exclusions
  excludesForceMajeure?: boolean;
  excludesOwnerCausedDelays?: boolean;
  excludesWeatherDelays?: boolean;
  excludesUnforeseenConditions?: boolean;

  // Bonus provisions
  hasEarlyCompletionBonus?: boolean;
  bonusRate?: MonetaryAmount;
  bonusCap?: MonetaryAmount;

  // Mutuality
  ownerDelayDamages?: boolean; // Subcontractor can claim for owner delays
}

// ========================================
// Schedule Clause Parameters
// ========================================

export interface ScheduleParameters {
  // Time criticality
  timeIsOfEssence?: boolean;

  // Duration
  contractDuration?: Duration;

  // Float ownership
  floatOwnership?: "contractor" | "owner" | "shared" | "project";

  // Milestones
  hasMilestones?: boolean;
  numberOfMilestones?: number;

  // Acceleration
  ownerCanAccelerate?: boolean;
  accelerationCompensation?: boolean; // Whether acceleration costs are paid

  // Delay notification
  delayNoticeRequired?: boolean;
  delayNoticePeriod?: Duration;

  // Schedule submission
  scheduleSubmissionRequired?: boolean;
  scheduleUpdateFrequency?: Duration;

  // Weather days
  weatherDayAllowance?: number;
  weatherDayThreshold?: string; // e.g., ">0.5 inches rain"

  // Extensions
  extensionForUnforeseenConditions?: boolean;
  extensionForOwnerChanges?: boolean;
}

// ========================================
// Termination Clause Parameters
// ========================================

export interface TerminationParameters {
  // Termination types available
  terminationForConvenience?: boolean;
  terminationForCause?: boolean;
  terminationForDefault?: boolean;

  // Notice requirements
  convenienceNoticePeriod?: Duration;
  causeNoticePeriod?: Duration;
  curePeriod?: Duration; // Time to cure before termination

  // Termination compensation
  convenienceCompensation?:
    | "work_performed"
    | "work_plus_profit"
    | "full_contract";
  profitPercentage?: Percentage; // % profit on unperformed work

  // Demobilization
  demobilizationCostsCovered?: boolean;

  // Rights on termination
  subcontractorCanTerminate?: boolean;
  suspensionRightsIncluded?: boolean;
  suspensionDurationTrigger?: Duration; // Non-payment period before suspension
}

// ========================================
// Insurance Clause Parameters
// ========================================

export interface InsuranceParameters {
  // General liability
  glRequired?: boolean;
  glPerOccurrence?: MonetaryAmount;
  glAggregate?: MonetaryAmount;

  // Workers compensation
  wcRequired?: boolean;
  wcStatutoryLimits?: boolean;
  employersLiability?: MonetaryAmount;

  // Auto liability
  autoRequired?: boolean;
  autoLimit?: MonetaryAmount;

  // Umbrella/excess
  umbrellaRequired?: boolean;
  umbrellaLimit?: MonetaryAmount;

  // Professional liability
  professionalLiabilityRequired?: boolean;
  professionalLiabilityLimit?: MonetaryAmount;

  // Additional insured
  additionalInsuredRequired?: boolean;
  additionalInsuredParties?: Party[];

  // Waiver of subrogation
  waiverOfSubrogation?: boolean;

  // Primary and non-contributory
  primaryNonContributory?: boolean;

  // Certificate requirements
  certificateDeadline?: Duration;

  // Builder's risk
  buildersRiskProvided?: "owner" | "contractor" | "subcontractor";
}

// ========================================
// Warranty Clause Parameters
// ========================================

export interface WarrantyParameters {
  // Warranty period
  warrantyPeriod?: Duration;
  warrantyStartTrigger?:
    | "substantial_completion"
    | "final_completion"
    | "owner_occupancy";

  // Extended warranties
  hasExtendedWarranty?: boolean;
  extendedWarrantyPeriod?: Duration;

  // Specific system warranties
  roofWarranty?: Duration;
  mechanicalWarranty?: Duration;
  electricalWarranty?: Duration;

  // Workmanship standard
  workmanshipStandard?:
    | "good"
    | "first_class"
    | "industry_standard"
    | "manufacturer_specs";

  // Correction obligations
  defectCorrectionPeriod?: Duration;
  emergencyResponseTime?: Duration;

  // Warranty bond
  warrantyBondRequired?: boolean;
  warrantyBondAmount?: MonetaryAmount;
}

// ========================================
// Change Order Clause Parameters
// ========================================

export interface ChangeOrderParameters {
  // Change order process
  writtenChangeOrderRequired?: boolean;

  // Pricing
  markupAllowed?: boolean;
  overheadPercentage?: Percentage;
  profitPercentage?: Percentage;
  totalMarkupCap?: Percentage;

  // Time extensions
  timeExtensionForChanges?: boolean;

  // Directed changes
  oralDirectionsAllowed?: boolean;
  constructiveChangesRecognized?: boolean;

  // Dispute resolution
  proceedWithDisputedWork?: boolean; // Must proceed even if disputed

  // Documentation
  dailyReportRequired?: boolean;
  costRecordsRequired?: boolean;

  // Minor changes
  minorChangeThreshold?: MonetaryAmount;
  fieldOrderAuthority?: MonetaryAmount;
}

// ========================================
// Dispute Resolution Clause Parameters
// ========================================

export interface DisputeResolutionParameters {
  // Resolution method
  primaryMethod: "litigation" | "arbitration" | "mediation" | "negotiation";

  // Multi-step process
  hasMultiStepProcess?: boolean;
  steps?: ("negotiation" | "mediation" | "arbitration" | "litigation")[];

  // Arbitration specifics
  arbitrationRules?: "AAA" | "JAMS" | "ICC" | "other";
  arbitratorCount?: 1 | 3;
  arbitrationBinding?: boolean;

  // Venue
  venue?: string; // City/State for proceedings
  governingLaw?: string; // State law that applies

  // Time limits
  noticeOfClaimPeriod?: Duration;

  // Cost allocation
  loserPaysProvision?: boolean;

  // Continuation of work
  workContinuesDuringDispute?: boolean;

  // Waiver of jury trial
  juryTrialWaived?: boolean;

  // Class action waiver
  classActionWaived?: boolean;
}

// ========================================
// Safety Clause Parameters
// ========================================

export interface SafetyParameters {
  // Compliance requirements
  oshaCompliance?: boolean;
  siteSpecificSafetyPlan?: boolean;

  // Reporting
  accidentReportingRequired?: boolean;
  reportingDeadline?: Duration;

  // PPE requirements
  ppeProvidedBy?: "contractor" | "subcontractor";

  // Drug testing
  drugTestingRequired?: boolean;
  backgroundChecksRequired?: boolean;

  // Safety meetings
  safetyMeetingsRequired?: boolean;
  meetingFrequency?: Duration;

  // Certifications
  certifiedWorkersRequired?: boolean;
  requiredCertifications?: string[];
}

// ========================================
// Confidentiality Clause Parameters
// ========================================

export interface ConfidentialityParameters {
  // Scope
  confidentialityScope?:
    | "project_info"
    | "pricing"
    | "all_info"
    | "trade_secrets";

  // Duration
  confidentialityDuration?: Duration;

  // Exclusions
  excludesPublicInfo?: boolean;
  excludesPriorKnowledge?: boolean;

  // Return/destruction
  returnOfMaterialsRequired?: boolean;

  // Survival
  survivesTermination?: boolean;
}

// ========================================
// Scope of Work Clause Parameters
// ========================================

export interface ScopeOfWorkParameters {
  // Scope definition
  scopeDefinitionClarity?: "detailed" | "moderate" | "vague";

  // Exclusions
  hasExplicitExclusions?: boolean;
  exclusions?: string[];

  // Inclusions beyond base scope
  includesCleanup?: boolean;
  includesProtection?: boolean;
  includesCoordination?: boolean;
  includesPermits?: boolean;
  includesShopDrawings?: boolean;

  // Standards
  specificationLevel?: string; // e.g., "Division 26"
  qualityStandard?: string;
}

// ========================================
// Union Type for All Parameters
// ========================================

export type ClauseParameters =
  | { type: "indemnity"; data: IndemnityParameters }
  | { type: "payment"; data: PaymentParameters }
  | { type: "liquidated_damages"; data: LiquidatedDamagesParameters }
  | { type: "schedule"; data: ScheduleParameters }
  | { type: "termination"; data: TerminationParameters }
  | { type: "insurance"; data: InsuranceParameters }
  | { type: "warranty"; data: WarrantyParameters }
  | { type: "change_orders"; data: ChangeOrderParameters }
  | { type: "dispute_resolution"; data: DisputeResolutionParameters }
  | { type: "safety"; data: SafetyParameters }
  | { type: "confidentiality"; data: ConfidentialityParameters }
  | { type: "scope_of_work"; data: ScopeOfWorkParameters }
  | { type: "other"; data: Record<string, unknown> };

// ========================================
// Parameter-based Risk Indicators
// ========================================

/**
 * Risk indicators derived from extracted parameters
 * Used for quantitative risk scoring
 */
export interface ParameterRiskIndicators {
  // Financial exposure
  maxFinancialExposure?: MonetaryAmount;
  cashFlowRiskDays?: number; // Days of delayed payment exposure
  retainageAtRisk?: MonetaryAmount;

  // Liability exposure
  indemnityBreadthScore?: number; // 0-100, higher = broader indemnity
  insuranceGapAmount?: MonetaryAmount;

  // Schedule risk
  liquidatedDamagesMaxExposure?: MonetaryAmount;
  noExtensionRisks?: string[]; // Events that don't qualify for extension

  // Operational constraints
  unusualRequirements?: string[];
  complianceBurden?: "low" | "medium" | "high";
}

// ========================================
// Benchmark Data for Comparison
// ========================================

/**
 * Industry benchmarks for parameter comparison
 * Used to determine if extracted values are "typical" or "aggressive"
 */
export interface ClauseBenchmark {
  clauseType: string;
  parameter: string;
  typicalValue: number | string;
  aggressiveThreshold: number | string;
  favorableThreshold: number | string;
  industrySource?: string;
  lastUpdated?: string;
}

/**
 * Default benchmarks for construction subcontracts
 */
export const CONSTRUCTION_BENCHMARKS: ClauseBenchmark[] = [
  {
    clauseType: "payment",
    parameter: "paymentTermDays",
    typicalValue: 30,
    aggressiveThreshold: 45,
    favorableThreshold: 21,
    industrySource: "AIA A401",
  },
  {
    clauseType: "payment",
    parameter: "retainagePercentage",
    typicalValue: 10,
    aggressiveThreshold: 15,
    favorableThreshold: 5,
    industrySource: "Industry standard",
  },
  {
    clauseType: "liquidated_damages",
    parameter: "capPercentage",
    typicalValue: 10,
    aggressiveThreshold: 20,
    favorableThreshold: 5,
    industrySource: "AGC guidelines",
  },
  {
    clauseType: "warranty",
    parameter: "warrantyPeriodMonths",
    typicalValue: 12,
    aggressiveThreshold: 24,
    favorableThreshold: 6,
    industrySource: "Industry standard",
  },
  {
    clauseType: "termination",
    parameter: "curePeriodDays",
    typicalValue: 7,
    aggressiveThreshold: 3,
    favorableThreshold: 14,
    industrySource: "AIA A401",
  },
];
