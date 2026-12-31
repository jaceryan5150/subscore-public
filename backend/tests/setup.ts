/**
 * Jest Test Setup
 * Configures test environment, mocks, and global setup/teardown
 */

import { verifyTestEnvironment } from "./utils/testDatabase";
import prisma from "../src/db/client";

// Set test environment variables
process.env.NODE_ENV = "test";
process.env.DATABASE_URL =
  process.env.TEST_DATABASE_URL || process.env.DATABASE_URL;
process.env.JWT_SECRET = "test-secret-key-for-testing-only";
process.env.STORAGE_TYPE = "local"; // Use local storage for tests
process.env.ENABLE_LLM_CACHE = "false"; // Disable caching in tests for predictability
process.env.ENABLE_TOKEN_COUNTING = "false"; // Disable token counting in tests
process.env.ALLOW_NO_ORIGIN = "true"; // Allow no origin for tests

// Mock environment variables for external services
process.env.OPENAI_API_KEY = process.env.OPENAI_API_KEY || "test-openai-key";
process.env.REDIS_URL = process.env.REDIS_URL || "redis://localhost:6379";

// Disable Sentry in tests
process.env.SENTRY_DSN = "";

// Increase test timeout for integration tests
jest.setTimeout(30000);

// Global setup
beforeAll(async () => {
  console.log("🧪 Starting test suite...");

  // Verify we're in a safe test environment
  verifyTestEnvironment();
});

// Global teardown
afterAll(async () => {
  console.log("✅ Test suite complete");

  // Disconnect from database
  await prisma.$disconnect();
});

// Mock console methods to reduce noise in test output (optional)
if (!process.env.DEBUG_TESTS) {
  global.console = {
    ...console,
    log: jest.fn(), // Suppress console.log
    debug: jest.fn(), // Suppress console.debug
    info: jest.fn(), // Suppress console.info
    // Keep warn and error for debugging
  };
}
