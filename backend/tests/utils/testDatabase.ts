/**
 * Test Database Utilities
 * Provides database setup, teardown, and seeding for tests
 */

import prisma from "../../src/db/client";
import { execSync } from "child_process";

/**
 * Reset database to clean state
 * Deletes all data from tables in correct order (respecting foreign keys)
 */
export async function resetDatabase(): Promise<void> {
  // Delete in reverse dependency order to avoid foreign key conflicts
  await prisma.clause.deleteMany({});
  await prisma.analysis.deleteMany({});
  await prisma.contract.deleteMany({});
  await prisma.user.deleteMany({});
  await prisma.organization.deleteMany({});

  console.log("🗑️  Database reset complete");
}

/**
 * Run database migrations for test database
 * Ensures test database schema is up to date
 */
export async function runMigrations(): Promise<void> {
  try {
    console.log("🔄 Running database migrations...");
    execSync("npx prisma migrate deploy", {
      env: {
        ...process.env,
        DATABASE_URL: process.env.TEST_DATABASE_URL || process.env.DATABASE_URL,
      },
      stdio: "inherit",
    });
    console.log("✅ Migrations complete");
  } catch (error) {
    console.error("❌ Migration failed:", error);
    throw error;
  }
}

/**
 * Seed database with test data
 * Creates minimal data needed for basic tests
 */
export async function seedTestDatabase(): Promise<void> {
  console.log("🌱 Seeding test database...");

  // Create test organization
  const testOrg = await prisma.organization.create({
    data: {
      id: "test-org-e2e",
      name: "Test Organization E2E",
    },
  });

  // Create test user
  const testUser = await prisma.user.create({
    data: {
      id: "test-user-e2e",
      email: "test@e2e.com",
      hashedPassword: "$2b$10$test.hash.for.e2e.testing.only",
      firstName: "Test",
      lastName: "User",
      role: "admin",
      organizationId: testOrg.id,
    },
  });

  console.log(`✅ Test database seeded`);
  console.log(`   Organization: ${testOrg.id}`);
  console.log(`   User: ${testUser.email}`);
}

/**
 * Check if test database is configured
 */
export function isTestDatabaseConfigured(): boolean {
  const testDbUrl = process.env.TEST_DATABASE_URL;
  const mainDbUrl = process.env.DATABASE_URL;

  if (!testDbUrl && mainDbUrl && mainDbUrl.includes("test")) {
    // DATABASE_URL is a test database
    return true;
  }

  if (testDbUrl && testDbUrl !== mainDbUrl) {
    // Separate test database is configured
    return true;
  }

  return false;
}

/**
 * Verify test environment is safe
 * Prevents accidentally running tests against production database
 */
export function verifyTestEnvironment(): void {
  if (process.env.NODE_ENV !== "test") {
    throw new Error(
      "Tests must run in NODE_ENV=test. " +
        "This prevents accidentally running tests against production database.",
    );
  }

  const dbUrl = process.env.TEST_DATABASE_URL || process.env.DATABASE_URL;
  if (!dbUrl) {
    throw new Error("DATABASE_URL or TEST_DATABASE_URL must be set for tests");
  }

  // Warn if using main database for tests
  if (
    !process.env.TEST_DATABASE_URL &&
    !dbUrl.includes("test") &&
    !dbUrl.includes("localhost")
  ) {
    console.warn(
      "⚠️  WARNING: No TEST_DATABASE_URL set. Using main DATABASE_URL for tests.",
    );
    console.warn(
      "   This may overwrite development data. Set TEST_DATABASE_URL to use a separate test database.",
    );
  }
}

/**
 * Get database stats (for debugging)
 */
export async function getDatabaseStats(): Promise<{
  organizations: number;
  users: number;
  contracts: number;
  analyses: number;
  clauses: number;
}> {
  const [organizations, users, contracts, analyses, clauses] =
    await Promise.all([
      prisma.organization.count(),
      prisma.user.count(),
      prisma.contract.count(),
      prisma.analysis.count(),
      prisma.clause.count(),
    ]);

  return { organizations, users, contracts, analyses, clauses };
}
