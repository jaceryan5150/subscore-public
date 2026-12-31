/**
 * Seed Test Data
 * Creates test organization and user for local development
 */

import { PrismaClient } from "@prisma/client";

const prisma = new PrismaClient();

async function seedTestData() {
  try {
    console.log("Seeding test data...");

    // Create test organization
    const org = await prisma.organization.upsert({
      where: { id: "test-org-456" },
      update: {},
      create: {
        id: "test-org-456",
        name: "Test Construction Company",
        industry: "Construction",
      },
    });

    console.log(`✓ Organization created: ${org.name} (${org.id})`);

    // Create test user
    const user = await prisma.user.upsert({
      where: { id: "test-user-123" },
      update: {},
      create: {
        id: "test-user-123",
        email: "test@example.com",
        hashedPassword: "$2b$10$dummy.hash.for.testing.purposes.only",
        organizationId: org.id,
        firstName: "Test",
        lastName: "User",
        role: "admin",
      },
    });

    console.log(`✓ User created: ${user.email} (${user.id})`);

    console.log("\n✅ Test data seeded successfully!");
    console.log("\nYou can now use:");
    console.log("  Organization ID: test-org-456");
    console.log("  User ID: test-user-123");
  } catch (error) {
    console.error("Error seeding test data:", error);
    throw error;
  } finally {
    await prisma.$disconnect();
  }
}

seedTestData();
