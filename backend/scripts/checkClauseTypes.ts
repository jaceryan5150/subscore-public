/**
 * Check Clause Types
 * Quick script to check if clause typing worked
 */

import { PrismaClient } from "@prisma/client";

const prisma = new PrismaClient();

async function checkClauseTypes() {
  try {
    const analysisId = "bf062b4a-7a54-491d-9a13-5075d2336c98";

    const clauses = await prisma.clause.findMany({
      where: {
        analysisId,
      },
      select: {
        id: true,
        index: true,
        clauseType: true,
        subType: true,
        text: true,
      },
      orderBy: {
        index: "asc",
      },
    });

    console.log(`\nFound ${clauses.length} clauses for analysis ${analysisId}:\n`);

    for (const clause of clauses) {
      console.log(`Clause ${clause.index}:`);
      console.log(`  Type: ${clause.clauseType || "NOT SET"}`);
      console.log(`  SubType: ${clause.subType || "none"}`);
      console.log(`  Text (first 100 chars): ${clause.text.substring(0, 100)}...`);
      console.log("");
    }
  } catch (error) {
    console.error("Error:", error);
  } finally {
    await prisma.$disconnect();
  }
}

checkClauseTypes();
