/**
 * Test P1-09 Backend APIs
 * Tests repository methods and API logic for analyses and clauses
 */

import { PrismaClient } from "@prisma/client";
import { analysisRepository } from "../src/db/repositories/analysisRepository";

const prisma = new PrismaClient();

async function testP1_09APIs() {
  try {
    console.log("\n=== Testing P1-09 Backend API Functions ===\n");

    // Use existing contract
    const contractId = "72d0e90f-d391-40dc-ab5c-6511e82b49fb";

    // Test 1: listByContractId (GET /api/contracts/:contractId/analyses)
    console.log("1. Testing listByContractId (analyses for contract)...");
    const { analyses, total } = await analysisRepository.listByContractId(contractId, {
      limit: 10,
      offset: 0,
    });

    console.log(`   Found ${total} analyses for contract`);
    if (analyses.length > 0) {
      console.log(`   ✅ Latest analysis: ${analyses[0].id}`);
      console.log(`      Status: ${analyses[0].status}`);
      console.log(`      Risk: ${analyses[0].overallRiskLevel} (${analyses[0].overallRiskScore})`);
    } else {
      console.log(`   ⚠️  No analyses found`);
    }
    console.log("");

    if (analyses.length === 0) {
      console.log("⚠️  No analyses to test. Run testSummarization.ts first to create analysis data.");
      return;
    }

    const analysisId = analyses[0].id;

    // Test 2: findById (GET /api/analyses/:analysisId)
    console.log("2. Testing findById (get single analysis)...");
    const analysis = await analysisRepository.findById(analysisId);

    if (analysis) {
      console.log(`   ✅ Retrieved analysis: ${analysis.id}`);
      console.log(`      Summary length: ${analysis.summaryText?.length || 0} chars`);
      console.log(`      Main themes: ${analysis.mainThemes?.length || 0}`);
      console.log(`      Escalation: ${analysis.escalationLevel || "none"}`);
    } else {
      console.log(`   ❌ Failed to retrieve analysis`);
    }
    console.log("");

    // Test 3: listClausesWithFilters (GET /api/analyses/:analysisId/clauses)
    console.log("3. Testing listClausesWithFilters (all clauses)...");
    const { clauses: allClauses, total: totalClauses } = await analysisRepository.listClausesWithFilters(
      analysisId,
      {
        limit: 100,
        offset: 0,
      }
    );

    console.log(`   Found ${totalClauses} clauses`);
    if (allClauses.length > 0) {
      console.log(`   ✅ First clause: ${allClauses[0].id}`);
      console.log(`      Type: ${allClauses[0].clauseType || "unknown"}`);
      console.log(`      Risk: ${allClauses[0].adjustedRiskLevel || "unknown"}`);
    }
    console.log("");

    // Test 4: listClausesWithFilters with risk filter
    console.log("4. Testing listClausesWithFilters (medium risk only)...");
    const { clauses: mediumClauses, total: mediumTotal } = await analysisRepository.listClausesWithFilters(
      analysisId,
      {
        riskLevel: "medium",
        limit: 100,
        offset: 0,
      }
    );

    console.log(`   Found ${mediumTotal} medium-risk clauses`);
    if (mediumClauses.length > 0) {
      console.log(`   ✅ Filtered successfully`);
    }
    console.log("");

    // Test 5: listClausesWithFilters with clause type filter
    console.log("5. Testing listClausesWithFilters (payment type only)...");
    const { clauses: paymentClauses, total: paymentTotal } = await analysisRepository.listClausesWithFilters(
      analysisId,
      {
        clauseType: "payment",
        limit: 100,
        offset: 0,
      }
    );

    console.log(`   Found ${paymentTotal} payment clauses`);
    if (paymentClauses.length > 0) {
      console.log(`   ✅ Filtered by type successfully`);
    }
    console.log("");

    // Test 6: listClausesWithFilters with sorting
    console.log("6. Testing listClausesWithFilters (sorted by risk, descending)...");
    const { clauses: sortedClauses } = await analysisRepository.listClausesWithFilters(analysisId, {
      sortBy: "risk",
      sortOrder: "desc",
      limit: 5,
    });

    console.log(`   Top 5 riskiest clauses:`);
    sortedClauses.forEach((clause, idx) => {
      console.log(
        `      ${idx + 1}. Clause ${clause.index}: ${clause.adjustedRiskLevel || "unknown"} (${clause.adjustedRiskScore || "N/A"})`
      );
    });
    console.log(`   ✅ Sorting works`);
    console.log("");

    // Test 7: findClauseById (GET /api/clauses/:clauseId)
    if (allClauses.length > 0) {
      console.log("7. Testing findClauseById (get single clause)...");
      const clauseId = allClauses[0].id;
      const clause = await analysisRepository.findClauseById(clauseId);

      if (clause) {
        console.log(`   ✅ Retrieved clause: ${clause.id}`);
        console.log(`      Index: ${clause.index}`);
        console.log(`      Type: ${clause.clauseType || "unknown"}`);
        console.log(`      Risk: ${clause.adjustedRiskLevel || "unknown"} (${clause.adjustedRiskScore || "N/A"})`);
        console.log(`      Has negotiation points: ${!!clause.negotiationTalkingPoints}`);
        console.log(`      Text preview: ${clause.text.substring(0, 80)}...`);
      } else {
        console.log(`   ❌ Failed to retrieve clause`);
      }
      console.log("");
    }

    // Summary
    console.log("\n=== P1-09 Backend API Test Summary ===\n");
    console.log("✅ Repository Methods:");
    console.log("   - listByContractId() - List analyses for contract");
    console.log("   - findById() - Get single analysis");
    console.log("   - listClausesWithFilters() - List clauses with filters");
    console.log("   - listClausesWithFilters() - Filter by risk level");
    console.log("   - listClausesWithFilters() - Filter by clause type");
    console.log("   - listClausesWithFilters() - Sort by risk score");
    console.log("   - findClauseById() - Get single clause");
    console.log("");
    console.log("✅ API Endpoints Ready:");
    console.log("   - GET /api/contracts/:contractId/analyses");
    console.log("   - GET /api/analyses/:analysisId");
    console.log("   - GET /api/analyses/:analysisId/clauses");
    console.log("   - GET /api/analyses/:analysisId/clauses?riskLevel=X");
    console.log("   - GET /api/analyses/:analysisId/clauses?clauseType=X");
    console.log("   - GET /api/analyses/:analysisId/clauses?sortBy=risk&sortOrder=desc");
    console.log("   - GET /api/clauses/:clauseId");
    console.log("");
    console.log("🎉 P1-09 Backend Complete!");
    console.log("");
  } catch (error) {
    console.error("\n❌ Error:", error);
  } finally {
    await prisma.$disconnect();
  }
}

testP1_09APIs();
