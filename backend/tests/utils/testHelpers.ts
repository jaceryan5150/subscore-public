/**
 * Test Helpers
 * Utilities for creating test data, tokens, and common operations
 */

import jwt from "jsonwebtoken";
import { randomUUID } from "crypto";

const JWT_SECRET = process.env.JWT_SECRET || "test-secret-key";

/**
 * Generate a valid JWT token for testing
 */
export function generateTestToken(
  payload: {
    userId?: string;
    organizationId?: string;
    email?: string;
    role?: string;
  } = {},
) {
  const defaultPayload = {
    userId: payload.userId || randomUUID(),
    organizationId: payload.organizationId || randomUUID(),
    email: payload.email || "test@example.com",
    role: payload.role || "admin",
  };

  return jwt.sign(defaultPayload, JWT_SECRET, { expiresIn: "1h" });
}

/**
 * Create test user data
 */
export function createTestUser(overrides: Record<string, unknown> = {}) {
  return {
    id: randomUUID(),
    email: "test@example.com",
    password: "hashed_password",
    role: "admin",
    organizationId: randomUUID(),
    createdAt: new Date(),
    ...overrides,
  };
}

/**
 * Create test organization data
 */
export function createTestOrganization(
  overrides: Record<string, unknown> = {},
) {
  return {
    id: randomUUID(),
    name: "Test Organization",
    createdAt: new Date(),
    ...overrides,
  };
}

/**
 * Create test contract data
 */
export function createTestContract(overrides: Record<string, unknown> = {}) {
  return {
    id: randomUUID(),
    title: "Test Contract",
    sourceFileUrl: "/uploads/test-contract.pdf",
    fileType: "application/pdf",
    fileSizeBytes: 50000,
    status: "pending",
    organizationId: randomUUID(),
    createdAt: new Date(),
    ...overrides,
  };
}

/**
 * Create test analysis data
 */
export function createTestAnalysis(
  contractId: string,
  overrides: Record<string, unknown> = {},
) {
  return {
    id: randomUUID(),
    contractId,
    status: "not_started",
    overallRiskScore: null,
    overallRiskLevel: null,
    summaryText: null,
    mainThemes: [],
    escalationLevel: null,
    llmModel: "gpt-4-turbo",
    promptVersion: "1.0.0",
    rulesetVersion: "1.0.0",
    createdAt: new Date(),
    ...overrides,
  };
}

/**
 * Create PDF buffer for testing file uploads
 */
export function createMockPDFBuffer(): Buffer {
  // Minimal valid PDF
  const pdfContent = `%PDF-1.4
1 0 obj
<<
/Type /Catalog
/Pages 2 0 R
>>
endobj
2 0 obj
<<
/Type /Pages
/Kids [3 0 R]
/Count 1
>>
endobj
3 0 obj
<<
/Type /Page
/Parent 2 0 R
/Resources <<
/Font <<
/F1 <<
/Type /Font
/Subtype /Type1
/BaseFont /Helvetica
>>
>>
>>
/MediaBox [0 0 612 792]
/Contents 4 0 R
>>
endobj
4 0 obj
<<
/Length 44
>>
stream
BT
/F1 12 Tf
100 700 Td
(Test Contract) Tj
ET
endstream
endobj
xref
0 5
0000000000 65535 f
0000000009 00000 n
0000000058 00000 n
0000000115 00000 n
0000000317 00000 n
trailer
<<
/Size 5
/Root 1 0 R
>>
startxref
410
%%EOF`;

  return Buffer.from(pdfContent, "utf-8");
}

/**
 * Wait for a condition with timeout
 */
export async function waitFor(
  condition: () => boolean | Promise<boolean>,
  timeoutMs: number = 5000,
  intervalMs: number = 100,
): Promise<void> {
  const startTime = Date.now();

  while (Date.now() - startTime < timeoutMs) {
    if (await condition()) {
      return;
    }
    await new Promise((resolve) => setTimeout(resolve, intervalMs));
  }

  throw new Error(`Condition not met within ${timeoutMs}ms`);
}
