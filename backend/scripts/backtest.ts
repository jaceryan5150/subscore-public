/**
 * Backtest Script - Golden Contracts Validation
 *
 * Runs analysis on all golden contracts and compares results
 * against manually verified expected outputs.
 *
 * Usage: npm run backtest
 */

import * as fs from "fs";
import * as path from "path";
import type {
  ExpectedOutput,
  ActualOutput,
  BacktestResult,
  BacktestSummary,
} from "../tests/golden-contracts/types";
import type { RiskLevel, ClauseType } from "@subscore/common";

// Paths
const GOLDEN_CONTRACTS_DIR = path.join(__dirname, "..", "tests", "golden-contracts");
const CONTRACTS_DIR = path.join(GOLDEN_CONTRACTS_DIR, "contracts");
const EXPECTED_DIR = path.join(GOLDEN_CONTRACTS_DIR, "expected");

/**
 * Load all expected output files
 */
function loadExpectedOutputs(): ExpectedOutput[] {
  const files = fs.readdirSync(EXPECTED_DIR);
  const expectedOutputs: ExpectedOutput[] = [];

  for (const file of files) {
    if (file === "TEMPLATE-expected.json") continue; // Skip template
    if (!file.endsWith("-expected.json")) continue;

    const filePath = path.join(EXPECTED_DIR, file);
    const content = fs.readFileSync(filePath, "utf-8");
    const expected = JSON.parse(content) as ExpectedOutput;

    // Skip if not yet manually analyzed
    if (expected.expectedOverallRiskScore === 0) {
      console.log(`⚠️  Skipping ${file}: Not yet manually analyzed`);
      continue;
    }

    expectedOutputs.push(expected);
  }

  return expectedOutputs;
}

/**
 * Run analysis on a single contract
 *
 * TODO: Once manual analysis is complete, implement actual analysis call
 * For now, returns mock data structure
 */
async function analyzeContract(contractFile: string): Promise<ActualOutput> {
  const contractPath = path.join(CONTRACTS_DIR, contractFile);

  if (!fs.existsSync(contractPath)) {
    return {
      contractFile,
      overallRiskScore: null,
      overallRiskLevel: null,
      highRiskClauseCount: 0,
      highRiskClauseTypes: [],
      detectedClauseTypes: [],
      analysisId: null,
      error: `Contract file not found: ${contractFile}`,
    };
  }

  // TODO: Implement actual analysis
  // This would involve:
  // 1. Upload contract via API or direct service call
  // 2. Trigger analysis
  // 3. Wait for completion
  // 4. Fetch results
  // 5. Extract relevant fields

  console.log(`  TODO: Implement analysis for ${contractFile}`);

  return {
    contractFile,
    overallRiskScore: null,
    overallRiskLevel: null,
    highRiskClauseCount: 0,
    highRiskClauseTypes: [],
    detectedClauseTypes: [],
    analysisId: null,
    error: "Analysis not yet implemented - waiting for manual baseline",
  };
}

/**
 * Compare expected vs actual output
 */
function compareResults(expected: ExpectedOutput, actual: ActualOutput): BacktestResult {
  const errors: string[] = [];
  if (actual.error) {
    errors.push(actual.error);
  }

  // Risk Score Test
  const riskScorePassed =
    actual.overallRiskScore !== null &&
    actual.overallRiskScore >= expected.acceptableRiskScoreRange.min &&
    actual.overallRiskScore <= expected.acceptableRiskScoreRange.max;

  const riskScoreDifference =
    actual.overallRiskScore !== null
      ? Math.abs(actual.overallRiskScore - expected.expectedOverallRiskScore)
      : null;

  // High-Risk Clauses Test
  const highRiskClausesPassed =
    actual.highRiskClauseCount >= expected.expectedHighRiskClauses.minCount;

  // Clause Detection Test
  const missingTypes = expected.expectedClauseTypes.mustDetect.filter(
    (type) => !actual.detectedClauseTypes.includes(type)
  );
  const clauseDetectionPassed = missingTypes.length === 0;

  const passed = riskScorePassed && highRiskClausesPassed && clauseDetectionPassed && errors.length === 0;

  return {
    contractFile: expected.contractFile,
    passed,

    riskScoreTest: {
      expected: expected.expectedOverallRiskScore,
      actual: actual.overallRiskScore,
      acceptable: expected.acceptableRiskScoreRange,
      passed: riskScorePassed,
      difference: riskScoreDifference || undefined,
    },

    highRiskClausesTest: {
      expectedMinCount: expected.expectedHighRiskClauses.minCount,
      actualCount: actual.highRiskClauseCount,
      expectedTypes: expected.expectedHighRiskClauses.clauseTypes,
      actualTypes: actual.highRiskClauseTypes,
      passed: highRiskClausesPassed,
    },

    clauseDetectionTest: {
      expectedTypes: expected.expectedClauseTypes.mustDetect,
      actualTypes: actual.detectedClauseTypes,
      missingTypes,
      passed: clauseDetectionPassed,
    },

    errors,
  };
}

/**
 * Print backtest result for a single contract
 */
function printResult(result: BacktestResult): void {
  const icon = result.passed ? "✓" : "✗";
  const color = result.passed ? "\x1b[32m" : "\x1b[31m"; // Green or Red
  const reset = "\x1b[0m";

  console.log(`\n${color}${icon} ${result.contractFile}${reset}`);

  // Risk Score
  const scoreIcon = result.riskScoreTest.passed ? "✓" : "✗";
  console.log(
    `  ${scoreIcon} Risk Score: ${result.riskScoreTest.actual ?? "N/A"} ` +
      `(expected ${result.riskScoreTest.expected} ` +
      `±${Math.abs(result.riskScoreTest.acceptable.max - result.riskScoreTest.expected)})`
  );
  if (result.riskScoreTest.difference !== undefined) {
    console.log(`     Difference: ${result.riskScoreTest.difference} points`);
  }

  // High-Risk Clauses
  const clauseIcon = result.highRiskClausesTest.passed ? "✓" : "✗";
  console.log(
    `  ${clauseIcon} High-Risk Clauses: ${result.highRiskClausesTest.actualCount} detected ` +
      `(min ${result.highRiskClausesTest.expectedMinCount} required)`
  );

  // Clause Detection
  const detectionIcon = result.clauseDetectionTest.passed ? "✓" : "✗";
  console.log(
    `  ${detectionIcon} Clause Detection: ${result.clauseDetectionTest.actualTypes.length}/${result.clauseDetectionTest.expectedTypes.length} types found`
  );
  if (result.clauseDetectionTest.missingTypes.length > 0) {
    console.log(`     Missing: ${result.clauseDetectionTest.missingTypes.join(", ")}`);
  }

  // Errors
  if (result.errors.length > 0) {
    console.log(`  Errors:`);
    result.errors.forEach((err) => console.log(`    - ${err}`));
  }
}

/**
 * Print summary of all backtest results
 */
function printSummary(summary: BacktestSummary): void {
  console.log("\n" + "=".repeat(60));
  console.log("BACKTEST SUMMARY");
  console.log("=".repeat(60));

  console.log(`\nTotal Contracts: ${summary.totalContracts}`);
  console.log(`✓ Passed: ${summary.passed}`);
  console.log(`✗ Failed: ${summary.failed}`);
  console.log(`Pass Rate: ${(summary.passRate * 100).toFixed(1)}%`);

  if (summary.totalContracts > 0) {
    console.log(`\nAverage Risk Score Error: ±${summary.avgRiskScoreError.toFixed(1)} points`);
    console.log(`Max Risk Score Error: ${summary.maxRiskScoreError.toFixed(1)} points`);
    console.log(`Clause Detection Rate: ${(summary.clauseDetectionRate * 100).toFixed(1)}%`);
    console.log(`High-Risk Detection Rate: ${(summary.highRiskDetectionRate * 100).toFixed(1)}%`);
  }

  console.log("\n" + "=".repeat(60));

  if (summary.passRate >= 0.9) {
    console.log("✓ PASS: Backtest passed with 90%+ accuracy");
  } else {
    console.log("✗ FAIL: Backtest did not meet 90% pass threshold");
  }
}

/**
 * Main backtest execution
 */
async function runBacktest(): Promise<void> {
  console.log("Running backtest on golden contracts...\n");

  const expectedOutputs = loadExpectedOutputs();

  if (expectedOutputs.length === 0) {
    // E2 fix: fail closed. Previously this `return`ed, so Node exited 0 and a CI step
    // wrapping `npm run backtest` read GREEN while validating zero contracts. A
    // regression harness that validated nothing must never masquerade as a pass.
    console.error("✗ NOTHING VALIDATED: no populated golden-contract baselines.");
    console.error("All expected/*.json are placeholders (expectedOverallRiskScore: 0) —");
    console.error("this suite is WIP scaffolding; see backend/tests/golden-contracts/README.md.");
    console.error("Exiting non-zero so this cannot be read as a passing backtest.");
    process.exit(1);
  }

  console.log(`Found ${expectedOutputs.length} contracts ready for testing\n`);

  const results: BacktestResult[] = [];

  for (const expected of expectedOutputs) {
    console.log(`Analyzing ${expected.contractFile}...`);
    const actual = await analyzeContract(expected.contractFile);
    const result = compareResults(expected, actual);
    results.push(result);
    printResult(result);
  }

  // Calculate summary
  const totalContracts = results.length;
  const passed = results.filter((r) => r.passed).length;
  const failed = totalContracts - passed;
  const passRate = totalContracts > 0 ? passed / totalContracts : 0;

  const riskScoreErrors = results
    .filter((r) => r.riskScoreTest.difference !== undefined)
    .map((r) => r.riskScoreTest.difference!);

  const avgRiskScoreError =
    riskScoreErrors.length > 0
      ? riskScoreErrors.reduce((sum, val) => sum + val, 0) / riskScoreErrors.length
      : 0;

  const maxRiskScoreError = riskScoreErrors.length > 0 ? Math.max(...riskScoreErrors) : 0;

  const clauseDetectionRate =
    totalContracts > 0
      ? results.filter((r) => r.clauseDetectionTest.passed).length / totalContracts
      : 0;

  const highRiskDetectionRate =
    totalContracts > 0
      ? results.filter((r) => r.highRiskClausesTest.passed).length / totalContracts
      : 0;

  const summary: BacktestSummary = {
    totalContracts,
    passed,
    failed,
    passRate,
    avgRiskScoreError,
    maxRiskScoreError,
    clauseDetectionRate,
    highRiskDetectionRate,
    results,
  };

  printSummary(summary);

  // Exit with appropriate code
  process.exit(passRate >= 0.9 ? 0 : 1);
}

// Run backtest
runBacktest().catch((err) => {
  console.error("Backtest failed with error:", err);
  process.exit(1);
});
