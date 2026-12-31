/**
 * Seed Admin Users Script
 * Creates super admin users for local development
 *
 * Run with: npx ts-node scripts/seedAdmins.ts
 */

import bcrypt from "bcrypt";
import { PrismaClient } from "@prisma/client";

const prisma = new PrismaClient();

const BCRYPT_SALT_ROUNDS = 10;

// Seed password comes from the environment; the fallback is an obvious dev-only placeholder.
const SEED_PASSWORD = process.env.SEED_ADMIN_PASSWORD ?? "changeme-dev-only";

// Admin users to create (generic local-dev accounts)
const adminUsers = [
  {
    email: "admin@demo.example",
    password: SEED_PASSWORD,
    firstName: "Demo",
    lastName: "Admin",
  },
  {
    email: "analyst@demo.example",
    password: SEED_PASSWORD,
    firstName: "Demo",
    lastName: "Analyst",
  },
];

async function main() {
  console.log("🔧 Starting admin user seeding...\n");

  // Create or find the admin organization
  let adminOrg = await prisma.organization.findFirst({
    where: { name: "SUBSCORE Admin" },
  });

  if (!adminOrg) {
    adminOrg = await prisma.organization.create({
      data: {
        name: "SUBSCORE Admin",
        industry: "Software/SaaS",
      },
    });
    console.log("✅ Created admin organization:", adminOrg.name);
  } else {
    console.log("ℹ️  Using existing admin organization:", adminOrg.name);
  }

  // Create admin users
  for (const user of adminUsers) {
    const existingUser = await prisma.user.findUnique({
      where: { email: user.email },
    });

    if (existingUser) {
      // Update to admin if not already
      if (existingUser.role !== "admin") {
        await prisma.user.update({
          where: { email: user.email },
          data: { role: "admin" },
        });
        console.log(`✅ Updated ${user.email} to admin role`);
      } else {
        console.log(`ℹ️  User ${user.email} already exists as admin`);
      }
    } else {
      // Create new admin user
      const hashedPassword = await bcrypt.hash(user.password, BCRYPT_SALT_ROUNDS);

      await prisma.user.create({
        data: {
          email: user.email,
          hashedPassword,
          role: "admin",
          firstName: user.firstName,
          lastName: user.lastName,
          organizationId: adminOrg.id,
        },
      });

      console.log(`✅ Created admin user: ${user.email}`);
    }
  }

  console.log("\n========================================");
  console.log("🎉 Admin users created successfully!");
  console.log("========================================");
  console.log("\nAdmin emails:");
  for (const user of adminUsers) {
    console.log(`  ${user.email}`);
  }
  console.log("\nℹ️  Passwords come from SEED_ADMIN_PASSWORD; change them after first login.");
}

main()
  .catch((e) => {
    console.error("❌ Error seeding admin users:", e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
