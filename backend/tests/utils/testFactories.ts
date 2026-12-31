/**
 * Test Data Factories
 * Helper functions to generate realistic test data
 */

import prisma from "../../src/db/client";
import crypto from "crypto";

/**
 * Create test organization
 */
export async function createTestOrganization(overrides?: {
  id?: string;
  name?: string;
}) {
  return await prisma.organization.create({
    data: {
      id: overrides?.id || `org-${crypto.randomUUID()}`,
      name: overrides?.name || `Test Organization ${Date.now()}`,
    },
  });
}

/**
 * Create test user
 */
export async function createTestUser(overrides?: {
  id?: string;
  email?: string;
  organizationId?: string;
  role?: "admin" | "user";
  firstName?: string;
  lastName?: string;
}) {
  // Create organization if not provided
  let organizationId = overrides?.organizationId;
  if (!organizationId) {
    const org = await createTestOrganization();
    organizationId = org.id;
  }

  return await prisma.user.create({
    data: {
      id: overrides?.id || `user-${crypto.randomUUID()}`,
      email: overrides?.email || `test-${Date.now()}@example.com`,
      hashedPassword: "$2b$10$test.hash.for.testing.only",
      firstName: overrides?.firstName || "Test",
      lastName: overrides?.lastName || "User",
      role: overrides?.role || "admin",
      organizationId,
    },
  });
}

/**
 * Create test contract
 */
export async function createTestContract(overrides?: {
  id?: string;
  title?: string;
  organizationId?: string;
  uploadedByUserId?: string;
  status?: "pending" | "processing" | "completed" | "failed";
  sourceFileUrl?: string;
  gcName?: string;
  projectName?: string;
}) {
  // Create organization if not provided
  let organizationId = overrides?.organizationId;
  let uploadedByUserId = overrides?.uploadedByUserId;

  if (!organizationId || !uploadedByUserId) {
    const user = await createTestUser({
      organizationId: organizationId,
    });
    organizationId = user.organizationId;
    uploadedByUserId = user.id;
  }

  return await prisma.contract.create({
    data: {
      id: overrides?.id || `contract-${crypto.randomUUID()}`,
      title: overrides?.title || `Test Contract ${Date.now()}`,
      sourceFileUrl:
        overrides?.sourceFileUrl || `/uploads/test-${Date.now()}.pdf`,
      fileType: "application/pdf",
      fileSizeBytes: 50000,
      status: overrides?.status || "pending",
      organizationId,
      uploadedByUserId,
      gcName: overrides?.gcName || "General Contractor LLC",
      projectName: overrides?.projectName || "Test Construction Project",
    },
  });
}

/**
 * Create test analysis
 */
export async function createTestAnalysis(overrides?: {
  id?: string;
  contractId?: string;
  status?: "pending" | "processing" | "completed" | "failed";
  overallRiskScore?: number;
  riskLevel?: "low" | "medium" | "high";
}) {
  // Create contract if not provided
  let contractId = overrides?.contractId;
  if (!contractId) {
    const contract = await createTestContract();
    contractId = contract.id;
  }

  return await prisma.analysis.create({
    data: {
      id: overrides?.id || `analysis-${crypto.randomUUID()}`,
      contractId,
      status: overrides?.status || "completed",
      overallRiskScore: overrides?.overallRiskScore || 65,
      riskLevel: overrides?.riskLevel || "medium",
      summary: "Test analysis summary",
      rawLlmOutput: JSON.stringify({ test: "data" }),
    },
  });
}

/**
 * Create test clause
 */
export async function createTestClause(overrides?: {
  id?: string;
  analysisId?: string;
  type?: string;
  text?: string;
  riskScore?: number;
  riskLevel?: "low" | "medium" | "high";
}) {
  // Create analysis if not provided
  let analysisId = overrides?.analysisId;
  if (!analysisId) {
    const analysis = await createTestAnalysis();
    analysisId = analysis.id;
  }

  return await prisma.clause.create({
    data: {
      id: overrides?.id || `clause-${crypto.randomUUID()}`,
      analysisId,
      type: overrides?.type || "paymentTerms",
      text:
        overrides?.text ||
        "Payment shall be made within 30 days of invoice receipt.",
      riskScore: overrides?.riskScore || 50,
      riskLevel: overrides?.riskLevel || "medium",
      explanation: "Test clause explanation",
      recommendation: "Test clause recommendation",
      parameters: JSON.stringify({
        paymentDays: 30,
        currency: "USD",
      }),
    },
  });
}

/**
 * Create complete test scenario
 * Creates organization → user → contract → analysis → clauses
 */
export async function createCompleteTestScenario() {
  const org = await createTestOrganization();
  const user = await createTestUser({ organizationId: org.id });
  const contract = await createTestContract({
    organizationId: org.id,
    uploadedByUserId: user.id,
    status: "completed",
  });
  const analysis = await createTestAnalysis({
    contractId: contract.id,
    status: "completed",
  });
  const clauses = await Promise.all([
    createTestClause({
      analysisId: analysis.id,
      type: "paymentTerms",
      riskLevel: "low",
    }),
    createTestClause({
      analysisId: analysis.id,
      type: "indemnification",
      riskLevel: "high",
    }),
    createTestClause({
      analysisId: analysis.id,
      type: "termination",
      riskLevel: "medium",
    }),
  ]);

  return {
    organization: org,
    user,
    contract,
    analysis,
    clauses,
  };
}

/**
 * Create test data with specific risk levels
 */
export async function createRiskScenario(riskLevel: "low" | "medium" | "high") {
  const riskScores = {
    low: 25,
    medium: 60,
    high: 85,
  };

  const scenario = await createCompleteTestScenario();

  // Update analysis with specified risk level
  await prisma.analysis.update({
    where: { id: scenario.analysis.id },
    data: {
      riskLevel,
      overallRiskScore: riskScores[riskLevel],
    },
  });

  return scenario;
}
