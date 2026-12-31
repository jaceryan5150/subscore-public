/**
 * Test Clause Typing
 * Directly trigger analysis and check results
 */

import { PrismaClient } from "@prisma/client";
import { startAnalysis } from "../src/agents/orchestrator";

const prisma = new PrismaClient();

async function testClauseTyping() {
  try {
    // Use the contract we just uploaded
    const contractId = "72d0e90f-d391-40dc-ab5c-6511e82b49fb";

    console.log(`\n=== Testing Clause Typing for contract ${contractId} ===\n`);

    // Get contract to find user and org
    const contract = await prisma.contract.findUnique({
      where: { id: contractId },
      include: { organization: true },
    });

    if (!contract) {
      throw new Error(`Contract ${contractId} not found`);
    }

    console.log(`Contract: ${contract.title}`);
    console.log(`Organization: ${contract.organization.name}`);

    // Find a user in that org
    const user = await prisma.user.findFirst({
      where: { organizationId: contract.organizationId },
    });

    if (!user) {
      throw new Error(`No user found for organization ${contract.organizationId}`);
    }

    console.log(`User: ${user.email}`);
    console.log(`\nStarting analysis...\n`);

    // Start analysis
    const result = await startAnalysis(contractId, user.id);

    if (!result.success) {
      console.error(`\n❌ Analysis failed: ${result.error}\n`);
      return;
    }

    console.log(`\n✅ Analysis completed: ${result.analysisId}\n`);

    // Check clause types
    const clauses = await prisma.clause.findMany({
      where: { analysisId: result.analysisId },
      select: {
        id: true,
        index: true,
        clauseType: true,
        subType: true,
        text: true,
        heading: true,
      },
      orderBy: { index: "asc" },
    });

    console.log(`\n=== Clause Types (${clauses.length} clauses) ===\n`);

    let typedCount = 0;
    const typeDistribution: Record<string, number> = {};

    for (const clause of clauses) {
      const type = clause.clauseType || "NOT SET";
      const subType = clause.subType ? ` (${clause.subType})` : "";

      console.log(`Clause ${clause.index}:`);
      console.log(`  Heading: ${clause.heading || "none"}`);
      console.log(`  Type: ${type}${subType}`);
      console.log(`  Text: ${clause.text.substring(0, 100)}...`);
      console.log("");

      if (clause.clauseType) {
        typedCount++;
        typeDistribution[clause.clauseType] = (typeDistribution[clause.clauseType] || 0) + 1;
      }
    }

    console.log(`\n=== Summary ===`);
    console.log(`Total clauses: ${clauses.length}`);
    console.log(`Typed clauses: ${typedCount}`);
    console.log(`Untyped clauses: ${clauses.length - typedCount}`);
    console.log(`\nType distribution:`);

    for (const [type, count] of Object.entries(typeDistribution).sort((a, b) => b[1] - a[1])) {
      console.log(`  ${type}: ${count}`);
    }

    if (typedCount === clauses.length) {
      console.log(`\n✅ SUCCESS: All clauses have been typed!\n`);
    } else {
      console.log(`\n⚠️  WARNING: ${clauses.length - typedCount} clauses are not typed\n`);
    }

  } catch (error) {
    console.error("\n❌ Error:", error);
  } finally {
    await prisma.$disconnect();
  }
}

testClauseTyping();
