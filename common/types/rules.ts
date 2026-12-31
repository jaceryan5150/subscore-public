/**
 * SUBSCORE APP - Rules Engine Types
 * Defines the schema for contract analysis rules
 * Rules are versioned and stored as JSON in the database
 */

import type { RiskLevel, ClauseType } from "./domain";

// ========================================
// Rule Pattern Matching
// ========================================

/**
 * RulePattern
 * Defines how to match clauses using regex, keywords, and semantic patterns
 */
export interface RulePattern {
  // Regex patterns (OR logic - any match triggers)
  mustMatch?: string[]; // Regex patterns that must match
  mustMatchAll?: string[]; // All regex patterns must match (AND logic)

  // Keyword patterns (case-insensitive)
  mustContainAll?: string[]; // All keywords must be present (AND logic)
  mustContainAny?: string[]; // Any keyword must be present (OR logic)
  mustNotContain?: string[]; // None of these keywords can be present

  // Phrase patterns (exact match, case-insensitive)
  containsPhrase?: string[]; // Exact phrase must appear

  // Heading patterns (for section-based matching)
  headingMatches?: string[]; // Heading must match one of these patterns
}

// ========================================
// Rule Conditions (Context Filters)
// ========================================

/**
 * RuleConditions
 * Contextual conditions that must be met for rule to apply
 * Useful for jurisdiction/trade-specific rules
 */
export interface RuleConditions {
  // Only apply if org has this risk tolerance
  riskProfileLevel?: RiskLevel[];

  // Only apply in these jurisdictions
  jurisdiction?: string[]; // e.g., ["California", "New York"]

  // Only apply for these trades
  trade?: string[]; // e.g., ["electrical", "plumbing"]

  // Only apply for these project types
  projectType?: string[]; // e.g., ["hospital", "school"]

  // Only apply if contract value exceeds this
  minContractValue?: number;

  // Only apply if these other clause types exist in contract
  requiresClauseTypes?: ClauseType[];

  // Only apply if these clause types DON'T exist
  excludesClauseTypes?: ClauseType[];
}

// ========================================
// Rule Actions (What to do when rule hits)
// ========================================

/**
 * RuleActions
 * Defines what happens when a rule matches a clause
 */
export interface RuleActions {
  // Add risk tags to clause
  addTags?: string[]; // e.g., ["shifted-risk", "cash-flow-risk"]

  // Set minimum risk level (can only increase, not decrease)
  setMinRiskLevel?: RiskLevel;

  // Adjust risk score (can be positive or negative)
  adjustRiskScore?: number; // e.g., +10, -5

  // Override clause type/subtype (for deterministic classification)
  setClauseType?: ClauseType;
  setClauseSubType?: string;

  // Add QA flags for cross-clause consistency checks
  addQaFlag?: string; // e.g., "broad_indemnity_without_cap"

  // Mark for escalation
  requiresEscalation?: boolean;

  // Add to global themes
  addToThemes?: string; // e.g., "Unfair risk allocation"
}

// ========================================
// Rule Metadata
// ========================================

export interface RuleMetadata {
  // Rule identification
  id: string; // Unique rule ID (e.g., "broad-indemnity-v1")
  name: string; // Human-readable name
  description: string; // What this rule detects and why it matters

  // Rule categorization
  category?: string; // e.g., "indemnity", "payment", "schedule"
  severity?: "low" | "medium" | "high" | "critical";

  // Rule execution
  weight: number; // Priority when multiple rules hit (higher = runs first)
  enabled: boolean; // Can disable without deleting

  // Rule provenance
  source?: string; // e.g., "legal_partner", "feedback_analysis", "manual"
  createdBy?: string; // User ID who created rule
  createdAt?: string;
  updatedAt?: string;

  // Rule examples & validation
  examples?: RuleExample[]; // Test cases for this rule
}

export interface RuleExample {
  text: string; // Sample clause text
  shouldMatch: boolean; // Whether rule should trigger
  expectedTags?: string[]; // Expected tags if it matches
  expectedRiskAdjustment?: number;
}

// ========================================
// Complete Rule Definition
// ========================================

/**
 * Rule
 * A single rule in the rules engine
 */
export interface Rule {
  // Metadata
  id: string;
  name: string;
  description: string;
  category?: string;
  severity?: "low" | "medium" | "high" | "critical";
  weight: number;
  enabled: boolean;

  // Which clause types this rule applies to
  clauseTypes: ClauseType[]; // Empty array = applies to all types

  // Pattern matching
  patterns: RulePattern;

  // Contextual conditions (optional)
  conditions?: RuleConditions;

  // Actions to take when rule matches
  actions: RuleActions;

  // Explanation templates
  explanation: string; // User-facing explanation of why this is risky

  // Examples & validation
  examples?: RuleExample[];

  // Provenance
  source?: string;
  createdBy?: string;
  createdAt?: string;
  updatedAt?: string;
}

// ========================================
// Ruleset (Collection of Rules)
// ========================================

/**
 * RulesetData
 * A versioned collection of rules (working format with parsed rules)
 * Note: domain.ts has Ruleset interface for DB persistence
 */
export interface RulesetData {
  // Metadata
  id: string;
  version: string; // Semantic version (e.g., "1.2.0")
  name: string;
  description?: string;

  // Rules
  rules: Rule[];

  // Versioning
  status: "draft" | "active" | "deprecated";
  baselineVersion?: string; // Parent version this was forked from

  // Evaluation metrics (from offline testing)
  metrics?: RulesetMetrics;

  // Provenance
  createdBy?: string;
  createdAt?: string;
  approvedBy?: string;
  approvedAt?: string;
  notes?: string;
}

export interface RulesetMetrics {
  // Accuracy metrics from evaluation
  sampleSize?: number;
  agreementRate?: number; // % agreement with human feedback
  falsePositiveRate?: number;
  falseNegativeRate?: number;

  // Performance metrics
  avgClausesPerRun?: number;
  avgRuleHitsPerClause?: number;
  avgProcessingTimeMs?: number;
}

// ========================================
// Rule Evaluation Results
// ========================================

/**
 * RuleHit
 * Result of a single rule evaluation
 */
export interface RuleHit {
  ruleId: string;
  ruleName: string;
  matched: boolean;
  tags: string[];
  riskAdjustment: number;
  explanation?: string;
  matchedPatterns?: string[]; // Which patterns triggered
}

/**
 * RuleEvaluationResult
 * Aggregated result of all rules for a clause
 */
export interface RuleEvaluationResult {
  clauseId: string;
  ruleHits: RuleHit[];
  aggregatedTags: string[];
  totalRiskAdjustment: number;
  minRiskLevel?: RiskLevel;
  qaFlags: string[];
  themes: string[];
  requiresEscalation: boolean;
}

// ========================================
// Cross-Clause Pattern Definitions
// ========================================

/**
 * CrossClausePattern
 * Defines relationships between multiple clauses
 * Used by QA/Consistency Agent
 */
export interface CrossClausePattern {
  id: string;
  name: string;
  description: string;

  // Pattern definition
  requires: {
    clauseType: ClauseType;
    tags?: string[]; // Must have these tags
    minRiskLevel?: RiskLevel;
  }[];

  // What to check
  check: {
    type: "missing_clause" | "inconsistent_values" | "conflicting_terms";
    targetClauseType?: ClauseType;
    message: string; // Warning message for users
  };

  // Actions
  actions: {
    addQaFlagToClauses?: string; // Flag to add to problematic clauses
    adjustOverallRisk?: number; // Adjust contract-level risk
    addToThemes?: string; // Add to contract themes
  };
}

// ========================================
// Rule Proposal (for Meta-Learning)
// ========================================

/**
 * RuleProposal
 * Suggested rule changes from meta-learning agent
 */
export interface RuleProposal {
  id: string;
  baseRulesetVersion: string;
  proposedVersion: string;

  // Proposed changes
  changes: {
    type: "add_rule" | "modify_rule" | "remove_rule" | "adjust_weights";
    ruleId?: string; // For modify/remove
    rule?: Rule; // For add/modify
    rationale: string; // Why this change is needed
  }[];

  // Supporting evidence
  evidence: {
    feedbackSampleSize: number;
    disagreementRate: number; // Before this change
    expectedDisagreementRate: number; // After this change
    examples: string[]; // Clause IDs that motivated this
  };

  // Review status
  status: "pending" | "approved" | "rejected";
  reviewedBy?: string;
  reviewedAt?: string;
  reviewNotes?: string;

  createdAt: string;
}

// ========================================
// Exported Constants
// ========================================

/**
 * Common risk tags used across rules
 */
export const COMMON_RISK_TAGS = {
  SHIFTED_RISK: "shifted-risk",
  CASH_FLOW_RISK: "cash-flow-risk",
  SCHEDULE_RISK: "schedule-risk",
  LIABILITY_RISK: "liability-risk",
  SCOPE_CREEP: "scope-creep",
  PAYMENT_DELAY: "payment-delay",
  UNFAIR_TERMINATION: "unfair-termination",
  BROAD_INDEMNITY: "broad-indemnity",
  HARSH_LDS: "harsh-liquidated-damages",
  MISSING_PROTECTION: "missing-protection",
} as const;

/**
 * Common clause categories
 */
export const CLAUSE_CATEGORIES = {
  RISK_ALLOCATION: "risk_allocation",
  PAYMENT_TERMS: "payment_terms",
  TIME_SCHEDULE: "time_schedule",
  SCOPE_CHANGES: "scope_changes",
  TERMINATION: "termination",
  DISPUTE: "dispute_resolution",
  INSURANCE: "insurance_requirements",
  WARRANTY: "warranty_obligations",
} as const;
