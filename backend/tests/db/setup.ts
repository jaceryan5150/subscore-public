/**
 * Test Database Setup
 * Sets up and tears down test database for integration tests
 */

import prisma from "../../src/db/client";

// Test data helpers
export const createTestOrganization = async (name = "Test Org") => {
  return await prisma.organization.create({
    data: { name },
  });
};

export const createTestUser = async (organizationId: string, email = "test@example.com") => {
  return await prisma.user.create({
    data: {
      organizationId,
      email,
      hashedPassword: "hashed_password_here",
      role: "admin",
      firstName: "Test",
      lastName: "User",
    },
  });
};

// Clean up database before/after tests
export const cleanupDatabase = async () => {
  // Delete in correct order to respect foreign keys
  await prisma.clauseFeedback.deleteMany({});
  await prisma.analysisCheckpoint.deleteMany({});
  await prisma.clause.deleteMany({});
  await prisma.analysis.deleteMany({});
  await prisma.contract.deleteMany({});
  await prisma.user.deleteMany({});
  await prisma.organization.deleteMany({});
  await prisma.ruleset.deleteMany({});
  await prisma.rulesetProposal.deleteMany({});
  await prisma.rulesetEvaluation.deleteMany({});
};

// Run before all tests
export const setupTestDatabase = async () => {
  await cleanupDatabase();
};

// Run after all tests
export const teardownTestDatabase = async () => {
  await cleanupDatabase();
  await prisma.$disconnect();
};
