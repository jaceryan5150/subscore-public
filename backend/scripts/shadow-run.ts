/**
 * Shadow Run Script - A/B Testing for Rulesets
 *
 * Runs analysis on the same contract with TWO different rulesets
 * and compares the results side-by-side.
 *
 * Use this before deploying a new ruleset to production to check for regressions.
 *
 * Usage:
 *   npm run shadow-run -- --contract-id=abc123 --ruleset-old=1.0.0 --ruleset-new=1.1.0
 */

import type { ShadowRunResult } from "../tests/golden-contracts/types";

interface Args {
  contractId: string;
  rulesetOld: string;
  rulesetNew: string;
}

/**
 * Parse command-line arguments
 */
function parseArgs(): Args | null {
  const args = process.argv.slice(2);
  let contractId: string | undefined;
  let rulesetOld: string | undefined;
  let rulesetNew: string | undefined;

  for (const arg of args) {
    if (arg.startsWith("--contract-id=")) {
      contractId = arg.split("=")[1];
    } else if (arg.startsWith("--ruleset-old=")) {
      rulesetOld = arg.split("=")[1];
    } else if (arg.startsWith("--ruleset-new=")) {
      rulesetNew = arg.split("=")[1];
    }
  }

  if (!contractId || !rulesetOld || !rulesetNew) {
    console.error("Usage: npm run shadow-run -- --contract-id=<id> --ruleset-old=<version> --ruleset-new=<version>");
    console.error("\nExample:");
    console.error("  npm run shadow-run -- --contract-id=abc123 --ruleset-old=1.0.0 --ruleset-new=1.1.0");
    return null;
  }

  return { contractId, rulesetOld, rulesetNew };
}

/**
 * Run analysis with a specific ruleset
 *
 * TODO: Implement actual analysis with ruleset selection
 */
async function runAnalysisWithRuleset(
  contractId: string,
  ruleset: string
): Promise<{
  overallRiskScore: number | null;
  overallRiskLevel: string | null;
  clauseCount: number;
  highRiskClauseCount: number;
}> {
  // TODO: Implement actual analysis
  // This would involve:
  // 1. Fetch contract from database
  // 2. Run analysis with specified ruleset version
  // 3. Extract results

  console.log(`  Running analysis for contract ${contractId} with ruleset ${ruleset}...`);
  console.log(`  TODO: Implement analysis with ruleset selection`);

  return {
    overallRiskScore: null,
    overallRiskLevel: null,
    clauseCount: 0,
    highRiskClauseCount: 0,
  };
}

/**
 * Compare two analysis results and make recommendation
 */
function compareAndRecommend(oldAnalysis: any, newAnalysis: any): ShadowRunResult["recommendation"] {
  // E1 fix: fail closed on incomparable data. If either run did not produce a numeric
  // overall score (the engine is unavailable, a run errored, or — today — the analysis
  // stub returns null), the deltas below are meaningless. Previously null scores
  // collapsed to riskScoreDelta = 0, every threshold passed, and the gate returned
  // "approve" with a green checkmark and exit 0. A regression gate must NEVER approve
  // on incomparable data: reject so the caller and CI see a non-zero exit.
  //
  // NOTE: this is the null-handling half of E1. It fixes the fail-open even once the
  // engine is implemented. Wiring runAnalysisWithRuleset to the real engine (so a
  // genuine comparison is possible) is tracked under E2/E3 (eval-engine implementation
  // vs. relabel-as-scaffolding — an open scope decision).
  // Number.isFinite (not `== null`) so a NaN score — which a bad score calc in the
  // real engine (E2/E3) could emit — also fails closed; NaN would otherwise slip past
  // every `NaN > threshold` comparison below and reach "approve".
  if (
    !Number.isFinite(oldAnalysis.overallRiskScore) ||
    !Number.isFinite(newAnalysis.overallRiskScore) ||
    oldAnalysis.overallRiskLevel == null ||
    newAnalysis.overallRiskLevel == null
  ) {
    return "reject";
  }

  const riskScoreDelta = Math.abs(newAnalysis.overallRiskScore - oldAnalysis.overallRiskScore);

  const riskLevelChanged = oldAnalysis.overallRiskLevel !== newAnalysis.overallRiskLevel;
  const clauseCountDelta = Math.abs(newAnalysis.clauseCount - oldAnalysis.clauseCount);
  const highRiskClauseCountDelta = Math.abs(newAnalysis.highRiskClauseCount - oldAnalysis.highRiskClauseCount);

  // Decision criteria
  if (riskScoreDelta > 20) {
    return "reject"; // Too much change in risk score
  }

  if (riskLevelChanged && riskScoreDelta > 10) {
    return "reject"; // Risk level changed significantly
  }

  if (highRiskClauseCountDelta > 2) {
    return "review"; // High-risk clause detection changed significantly
  }

  if (riskScoreDelta > 10 || clauseCountDelta > 5) {
    return "review"; // Moderate changes worth reviewing
  }

  return "approve"; // Minor changes, safe to deploy
}

/**
 * Print shadow run results
 */
function printResults(result: ShadowRunResult): void {
  console.log("\n" + "=".repeat(60));
  console.log("SHADOW RUN RESULTS");
  console.log("=".repeat(60));

  console.log(`\nContract ID: ${result.contractId}`);
  console.log(`Old Ruleset: ${result.rulesetOld}`);
  console.log(`New Ruleset: ${result.rulesetNew}`);

  // Old Analysis
  console.log("\n--- OLD RULESET RESULTS ---");
  console.log(`Risk Score:        ${result.oldAnalysis.overallRiskScore ?? "N/A"}`);
  console.log(`Risk Level:        ${result.oldAnalysis.overallRiskLevel ?? "N/A"}`);
  console.log(`Clauses Detected:  ${result.oldAnalysis.clauseCount}`);
  console.log(`High-Risk Clauses: ${result.oldAnalysis.highRiskClauseCount}`);

  // New Analysis
  console.log("\n--- NEW RULESET RESULTS ---");
  console.log(`Risk Score:        ${result.newAnalysis.overallRiskScore ?? "N/A"}`);
  console.log(`Risk Level:        ${result.newAnalysis.overallRiskLevel ?? "N/A"}`);
  console.log(`Clauses Detected:  ${result.newAnalysis.clauseCount}`);
  console.log(`High-Risk Clauses: ${result.newAnalysis.highRiskClauseCount}`);

  // Differences
  console.log("\n--- DIFFERENCES ---");
  console.log(`Risk Score Delta:           ${result.differences.riskScoreDelta > 0 ? "+" : ""}${result.differences.riskScoreDelta}`);
  console.log(`Risk Level Changed:         ${result.differences.riskLevelChanged ? "YES" : "NO"}`);
  console.log(`Clause Count Delta:         ${result.differences.clauseCountDelta > 0 ? "+" : ""}${result.differences.clauseCountDelta}`);
  console.log(`High-Risk Clause Delta:     ${result.differences.highRiskClauseCountDelta > 0 ? "+" : ""}${result.differences.highRiskClauseCountDelta}`);

  // Recommendation
  console.log("\n" + "=".repeat(60));
  const icon = result.recommendation === "approve" ? "✓" : result.recommendation === "review" ? "⚠" : "✗";
  const color =
    result.recommendation === "approve"
      ? "\x1b[32m"
      : result.recommendation === "review"
      ? "\x1b[33m"
      : "\x1b[31m";
  const reset = "\x1b[0m";

  console.log(`${color}${icon} RECOMMENDATION: ${result.recommendation.toUpperCase()}${reset}`);
  console.log("=".repeat(60));

  if (result.notes.length > 0) {
    console.log("\nNotes:");
    result.notes.forEach((note) => console.log(`  - ${note}`));
  }

  console.log("");
}

/**
 * Main shadow run execution
 */
async function runShadowRun(): Promise<void> {
  const args = parseArgs();
  if (!args) {
    process.exit(1);
  }

  console.log("Running shadow run...\n");
  console.log(`Contract:  ${args.contractId}`);
  console.log(`Comparing: ${args.rulesetOld} → ${args.rulesetNew}\n`);

  // Run analyses
  const oldAnalysis = await runAnalysisWithRuleset(args.contractId, args.rulesetOld);
  const newAnalysis = await runAnalysisWithRuleset(args.contractId, args.rulesetNew);

  // Calculate differences
  const riskScoreDelta =
    oldAnalysis.overallRiskScore !== null && newAnalysis.overallRiskScore !== null
      ? newAnalysis.overallRiskScore - oldAnalysis.overallRiskScore
      : 0;

  const riskLevelChanged = oldAnalysis.overallRiskLevel !== newAnalysis.overallRiskLevel;

  const clauseCountDelta = newAnalysis.clauseCount - oldAnalysis.clauseCount;
  const highRiskClauseCountDelta =
    newAnalysis.highRiskClauseCount - oldAnalysis.highRiskClauseCount;

  const recommendation = compareAndRecommend(oldAnalysis, newAnalysis);

  // Generate notes
  const notes: string[] = [];
  if (!Number.isFinite(oldAnalysis.overallRiskScore) || !Number.isFinite(newAnalysis.overallRiskScore)) {
    notes.push(
      "INCOMPARABLE: at least one ruleset produced no numeric score " +
        "(runAnalysisWithRuleset is not yet wired to the engine — see E2/E3). " +
        "Failing closed with REJECT (exit 1); this is NOT a validated approval."
    );
  }
  if (Math.abs(riskScoreDelta) > 20) {
    notes.push(`Risk score changed by ${Math.abs(riskScoreDelta)} points - investigate cause`);
  }
  if (riskLevelChanged) {
    notes.push(
      `Risk level changed from ${oldAnalysis.overallRiskLevel} to ${newAnalysis.overallRiskLevel}`
    );
  }
  if (Math.abs(highRiskClauseCountDelta) > 2) {
    notes.push(`High-risk clause detection changed significantly (${highRiskClauseCountDelta > 0 ? "+" : ""}${highRiskClauseCountDelta})`);
  }
  if (recommendation === "approve") {
    notes.push("Changes are minor and within acceptable thresholds");
  }

  const result: ShadowRunResult = {
    contractId: args.contractId,
    rulesetOld: args.rulesetOld,
    rulesetNew: args.rulesetNew,
    oldAnalysis,
    newAnalysis,
    differences: {
      riskScoreDelta,
      riskLevelChanged,
      clauseCountDelta,
      highRiskClauseCountDelta,
    },
    recommendation,
    notes,
  };

  printResults(result);

  // Exit code based on recommendation
  process.exit(recommendation === "reject" ? 1 : 0);
}

// Run shadow run
runShadowRun().catch((err) => {
  console.error("Shadow run failed with error:", err);
  process.exit(1);
});
