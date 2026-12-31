/**
 * Test Risk Assessment
 * Tests the end-to-end risk assessment functionality
 */

import { PrismaClient } from "@prisma/client";
import { startAnalysis } from "../src/agents/orchestrator";

const prisma = new PrismaClient();

async function testRiskAssessment() {
  try {
    // Upload a new test contract
    console.log(`\n=== Uploading test contract ===\n`);

    // Get the first organization
    const org = await prisma.organization.findFirst();
    if (!org) {
      throw new Error("No organization found. Please run seed script first.");
    }

    // Get a user from that org
    const user = await prisma.user.findFirst({
      where: { organizationId: org.id },
    });
    if (!user) {
      throw new Error(`No user found for organization ${org.id}`);
    }

    // Create a test contract
    const contract = await prisma.contract.create({
      data: {
        organizationId: org.id,
        uploadedByUserId: user.id,
        title: "P1-07 Risk Assessment Test",
        gcName: "Test General Contractor",
        projectName: "High-Rise Construction Project",
        status: "not_started",
        sourceFileUrl: "/uploads/test-contract.pdf", // Dummy path
        fileType: "application/pdf",
        fileSizeBytes: 10000,
      },
    });

    console.log(`Created test contract: ${contract.id}`);
    console.log(`Organization: ${org.name}`);
    console.log(`User: ${user.email}`);
    console.log(`\nStarting analysis...\n`);

    // Start analysis
    const result = await startAnalysis(contract.id, user.id);

    if (!result.success) {
      console.error(`\n❌ Analysis failed: ${result.error}\n`);
      return;
    }

    console.log(`\n✅ Analysis completed: ${result.analysisId}\n`);

    // Fetch analysis with overall risk
    const analysis = await prisma.analysis.findUnique({
      where: { id: result.analysisId },
    });

    if (!analysis) {
      throw new Error(`Analysis ${result.analysisId} not found`);
    }

    console.log(`\n=== Overall Risk Assessment ===`);
    console.log(`Risk Level: ${analysis.overallRiskLevel || "NOT SET"}`);
    console.log(`Risk Score: ${analysis.overallRiskScore || "NOT SET"}`);

    // Fetch clauses with risk assessments
    const clauses = await prisma.clause.findMany({
      where: { analysisId: result.analysisId },
      select: {
        id: true,
        index: true,
        clauseType: true,
        subType: true,
        text: true,
        heading: true,
        llmRiskLevel: true,
        llmRiskScore: true,
        llmExplanation: true,
        ruleHits: true,
        tags: true,
        adjustedRiskScore: true,
        adjustedRiskLevel: true,
      },
      orderBy: { index: "asc" },
    });

    console.log(`\n=== Clause Risk Assessments (${clauses.length} clauses) ===\n`);

    let assessedCount = 0;
    const riskDistribution: Record<string, number> = {
      low: 0,
      medium: 0,
      high: 0,
    };

    for (const clause of clauses) {
      const riskLevel = clause.adjustedRiskLevel || clause.llmRiskLevel || "NOT SET";
      const riskScore = clause.adjustedRiskScore || clause.llmRiskScore || "NOT SET";
      const ruleHitsStr = clause.ruleHits && clause.ruleHits.length > 0 ? clause.ruleHits.join(", ") : "none";
      const tagsStr = clause.tags && clause.tags.length > 0 ? clause.tags.join(", ") : "none";

      console.log(`Clause ${clause.index}:`);
      console.log(`  Type: ${clause.clauseType || "NOT SET"}${clause.subType ? ` (${clause.subType})` : ""}`);
      console.log(`  Risk: ${riskLevel} (score: ${riskScore})`);
      console.log(`  Rule Hits: ${ruleHitsStr}`);
      console.log(`  Tags: ${tagsStr}`);

      if (clause.llmExplanation) {
        console.log(`  Explanation: ${clause.llmExplanation.substring(0, 100)}...`);
      }

      console.log(`  Text: ${clause.text.substring(0, 80)}...`);
      console.log("");

      if (clause.adjustedRiskLevel) {
        assessedCount++;
        riskDistribution[clause.adjustedRiskLevel]++;
      }
    }

    console.log(`\n=== Summary ===`);
    console.log(`Total clauses: ${clauses.length}`);
    console.log(`Assessed clauses: ${assessedCount}`);
    console.log(`Unassessed clauses: ${clauses.length - assessedCount}`);
    console.log(`\nRisk distribution:`);
    console.log(`  High: ${riskDistribution.high}`);
    console.log(`  Medium: ${riskDistribution.medium}`);
    console.log(`  Low: ${riskDistribution.low}`);
    console.log(`\nOverall Risk: ${analysis.overallRiskLevel} (${analysis.overallRiskScore})`);

    if (assessedCount === clauses.length) {
      console.log(`\n✅ SUCCESS: All clauses have been risk-assessed!\n`);
    } else {
      console.log(`\n⚠️  WARNING: ${clauses.length - assessedCount} clauses were not assessed\n`);
    }
  } catch (error) {
    console.error("\n❌ Error:", error);
  } finally {
    await prisma.$disconnect();
  }
}

testRiskAssessment();
