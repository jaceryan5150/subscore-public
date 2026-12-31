/**
 * TypeScript types for Golden Contracts backtesting
 */

import type { RiskLevel, ClauseType } from "@subscore/common";

/**
 * Expected output for a golden contract
 * Manually filled in by domain experts after analyzing the contract
 */
export interface ExpectedOutput {
  /** Contract file name */
  contractFile: string;

  /** Brief description of the contract */
  description: string;

  /** Expected overall risk score (0-100) */
  expectedOverallRiskScore: number;

  /** Expected overall risk level */
  expectedOverallRiskLevel: RiskLevel;

  /** Acceptable range for overall risk score (±tolerance) */
  acceptableRiskScoreRange: {
    min: number;
    max: number;
    comment: string;
  };

  /** Expected high-risk clauses */
  expectedHighRiskClauses: {
    /** Minimum number of high-risk clauses that should be detected */
    minCount: number;
    /** Expected clause types for high-risk clauses */
    clauseTypes: ClauseType[];
    comment: string;
  };

  /** Clause types that MUST be detected */
  expectedClauseTypes: {
    /** List of clause types that must be present */
    mustDetect: ClauseType[];
    comment: string;
  };

  /** Key risk factors identified manually */
  keyRiskFactors: string[];

  /** Additional notes from manual analysis */
  notes: string;
}

/**
 * Result from analyzing a contract during backtest
 */
export interface ActualOutput {
  contractFile: string;
  overallRiskScore: number | null;
  overallRiskLevel: RiskLevel | null;
  highRiskClauseCount: number;
  highRiskClauseTypes: ClauseType[];
  detectedClauseTypes: ClauseType[];
  analysisId: string | null;
  error?: string;
}

/**
 * Result of comparing expected vs actual for a single contract
 */
export interface BacktestResult {
  contractFile: string;
  passed: boolean;

  riskScoreTest: {
    expected: number;
    actual: number | null;
    acceptable: { min: number; max: number };
    passed: boolean;
    difference?: number;
  };

  highRiskClausesTest: {
    expectedMinCount: number;
    actualCount: number;
    expectedTypes: ClauseType[];
    actualTypes: ClauseType[];
    passed: boolean;
  };

  clauseDetectionTest: {
    expectedTypes: ClauseType[];
    actualTypes: ClauseType[];
    missingTypes: ClauseType[];
    passed: boolean;
  };

  errors: string[];
}

/**
 * Summary of backtest run across all contracts
 */
export interface BacktestSummary {
  totalContracts: number;
  passed: number;
  failed: number;
  passRate: number;

  avgRiskScoreError: number;
  maxRiskScoreError: number;

  clauseDetectionRate: number;
  highRiskDetectionRate: number;

  results: BacktestResult[];
}

/**
 * Options for shadow run (A/B testing rulesets)
 */
export interface ShadowRunOptions {
  contractId: string;
  rulesetOld: string;
  rulesetNew: string;
}

/**
 * Result of shadow run comparison
 */
export interface ShadowRunResult {
  contractId: string;
  rulesetOld: string;
  rulesetNew: string;

  oldAnalysis: {
    overallRiskScore: number | null;
    overallRiskLevel: RiskLevel | null;
    clauseCount: number;
    highRiskClauseCount: number;
  };

  newAnalysis: {
    overallRiskScore: number | null;
    overallRiskLevel: RiskLevel | null;
    clauseCount: number;
    highRiskClauseCount: number;
  };

  differences: {
    riskScoreDelta: number;
    riskLevelChanged: boolean;
    clauseCountDelta: number;
    highRiskClauseCountDelta: number;
  };

  recommendation: "approve" | "review" | "reject";
  notes: string[];
}
