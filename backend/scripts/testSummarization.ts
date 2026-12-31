/**
 * Test Summarization Agent
 * Tests the complete pipeline: parsing → typing → risk → negotiation → summarization
 */

import { PrismaClient } from "@prisma/client";
import { startAnalysis } from "../src/agents/orchestrator";

const prisma = new PrismaClient();

async function testSummarization() {
  try {
    // Use the existing contract ID
    const contractId = "72d0e90f-d391-40dc-ab5c-6511e82b49fb";

    console.log(`\n=== Testing Full Pipeline with Summarization ===\n`);
    console.log(`Contract ID: ${contractId}\n`);

    // Get contract details
    const contract = await prisma.contract.findUnique({
      where: { id: contractId },
      include: { organization: true, uploadedBy: true },
    });

    if (!contract) {
      throw new Error(`Contract ${contractId} not found`);
    }

    console.log(`Contract: ${contract.title}`);
    console.log(`Organization: ${contract.organization.name}`);
    console.log(`User: ${contract.uploadedBy.email}`);
    console.log(`\nStarting analysis with full pipeline...\n`);

    // Start analysis
    const result = await startAnalysis(contractId, contract.uploadedByUserId);

    if (!result.success) {
      console.error(`\n❌ Analysis failed: ${result.error}\n`);
      return;
    }

    console.log(`\n✅ Analysis completed: ${result.analysisId}\n`);

    // Fetch analysis with all results
    const analysis = await prisma.analysis.findUnique({
      where: { id: result.analysisId },
    });

    if (!analysis) {
      throw new Error(`Analysis ${result.analysisId} not found`);
    }

    console.log(`\n=== Analysis Results ===`);
    console.log(`Risk Level: ${analysis.overallRiskLevel || "NOT SET"}`);
    console.log(`Risk Score: ${analysis.overallRiskScore || "NOT SET"}`);
    console.log(`Escalation Level: ${analysis.escalationLevel || "NOT SET"}`);
    console.log(`Main Themes: ${analysis.mainThemes?.join(", ") || "none"}`);

    // Check for summary
    if (analysis.summaryText) {
      console.log(`\n=== Executive Summary ===`);
      console.log(analysis.summaryText);
      console.log(`\nSummary Length: ${analysis.summaryText.length} characters`);
    } else {
      console.log(`\n⚠️  WARNING: No summary text generated!\n`);
    }

    // Fetch clauses with all analysis data
    const clauses = await prisma.clause.findMany({
      where: { analysisId: result.analysisId },
      select: {
        id: true,
        index: true,
        clauseType: true,
        subType: true,
        text: true,
        adjustedRiskLevel: true,
        adjustedRiskScore: true,
        ruleHits: true,
        tags: true,
        suggestedRevision: true,
        negotiationPoints: true,
      },
      orderBy: { index: "asc" },
    });

    console.log(`\n=== Clause Analysis (${clauses.length} clauses) ===\n`);

    let clausesWithRecommendations = 0;
    let clausesWithRevisions = 0;
    const priorityCounts: Record<string, number> = {
      must_negotiate: 0,
      should_negotiate: 0,
      acceptable_with_conditions: 0,
      acceptable: 0,
    };

    for (const clause of clauses) {
      const hasRecommendations = !!clause.negotiationPoints;
      const hasRevision = !!clause.suggestedRevision;

      if (hasRecommendations) clausesWithRecommendations++;
      if (hasRevision) clausesWithRevisions++;

      console.log(`Clause ${clause.index}:`);
      console.log(`  Type: ${clause.clauseType || "NOT SET"}${clause.subType ? ` (${clause.subType})` : ""}`);
      console.log(`  Risk: ${clause.adjustedRiskLevel || "NOT SET"} (${clause.adjustedRiskScore || "N/A"})`);
      console.log(`  Rule Hits: ${clause.ruleHits?.join(", ") || "none"}`);
      console.log(`  Tags: ${clause.tags?.join(", ") || "none"}`);

      if (hasRecommendations) {
        try {
          const recommendations = JSON.parse(clause.negotiationPoints!);
          const priority = inferPriorityFromRecommendations(recommendations);
          priorityCounts[priority]++;

          console.log(`  Priority: ${priority}`);
          console.log(`  Strategy: ${recommendations.strategy || "N/A"}`);

          if (recommendations.points && recommendations.points.length > 0) {
            console.log(`  Negotiation Points:`);
            recommendations.points.forEach((point: string, idx: number) => {
              console.log(`    ${idx + 1}. ${point}`);
            });
          }

          if (recommendations.fallback) {
            console.log(`  Fallback: ${recommendations.fallback}`);
          }
        } catch (error) {
          console.log(`  Recommendations: ${clause.negotiationPoints?.substring(0, 100)}...`);
        }
      } else {
        console.log(`  Recommendations: none`);
      }

      if (hasRevision) {
        console.log(`  Suggested Revision: ${clause.suggestedRevision.substring(0, 150)}...`);
      }

      console.log(`  Text: ${clause.text.substring(0, 100)}...`);
      console.log("");
    }

    console.log(`\n=== Pipeline Summary ===`);
    console.log(`Total clauses: ${clauses.length}`);
    console.log(`Clauses with recommendations: ${clausesWithRecommendations}`);
    console.log(`Clauses with suggested revisions: ${clausesWithRevisions}`);
    console.log(`\nNegotiation Priority Distribution:`);
    console.log(`  Must Negotiate: ${priorityCounts.must_negotiate}`);
    console.log(`  Should Negotiate: ${priorityCounts.should_negotiate}`);
    console.log(`  Acceptable with Conditions: ${priorityCounts.acceptable_with_conditions}`);
    console.log(`  Acceptable: ${priorityCounts.acceptable}`);
    console.log(`\nOverall Escalation: ${analysis.escalationLevel || "NOT SET"}`);

    // Validate full pipeline completion
    const allComplete =
      clauses.length > 0 &&
      clauses.every((c) => c.clauseType) && // All typed
      clauses.every((c) => c.adjustedRiskLevel) && // All risk-assessed
      clausesWithRecommendations > 0 && // Has recommendations
      analysis.escalationLevel && // Has escalation
      analysis.summaryText; // Has summary

    if (allComplete) {
      console.log(`\n✅ SUCCESS: Full pipeline completed with summarization!`);
      console.log(`   - Parsing: ✓`);
      console.log(`   - Clause Typing: ✓`);
      console.log(`   - Risk Assessment: ✓`);
      console.log(`   - Negotiation Recommendations: ✓`);
      console.log(`   - Executive Summary: ✓`);
      console.log(`\n🎉 Phase 1 Analysis Pipeline Complete! (P1-05 through P1-08)\n`);
    } else {
      console.log(`\n⚠️  WARNING: Pipeline incomplete`);
      if (!analysis.summaryText) console.log(`   ✗ Missing executive summary`);
      if (!clauses.every((c) => c.clauseType)) console.log(`   ✗ Not all clauses typed`);
      if (!clauses.every((c) => c.adjustedRiskLevel)) console.log(`   ✗ Not all clauses risk-assessed`);
      if (clausesWithRecommendations === 0) console.log(`   ✗ No negotiation recommendations`);
      if (!analysis.escalationLevel) console.log(`   ✗ No escalation level set`);
      console.log("");
    }
  } catch (error) {
    console.error("\n❌ Error:", error);
  } finally {
    await prisma.$disconnect();
  }
}

// Helper to infer priority from recommendation structure
function inferPriorityFromRecommendations(recommendations: any): string {
  const strategy = recommendations.strategy?.toLowerCase() || "";

  if (strategy.includes("must") || strategy.includes("critical") || strategy.includes("mandatory")) {
    return "must_negotiate";
  }
  if (strategy.includes("should") || strategy.includes("recommended") || strategy.includes("address")) {
    return "should_negotiate";
  }
  if (strategy.includes("conditions") || strategy.includes("if")) {
    return "acceptable_with_conditions";
  }
  return "acceptable";
}

testSummarization();
