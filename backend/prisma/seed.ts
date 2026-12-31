/**
 * Seed Script — Summit Builders LLC Demo Data
 *
 * Creates realistic construction subcontractor data for the demo:
 * - 1 organization (Summit Builders LLC — electrical sub, central Texas)
 * - 1 admin user (Sam Rivera, GM)
 * - 5 projects at various stages
 * - 3 estimates with line items + markups
 * - 4 bids at various stages
 * - Contracts linked to projects
 * - Daily logs, RFIs, change orders on active projects
 * - Substrate events demonstrating cross-module intelligence
 *
 * Usage: npx prisma db seed
 * Or:    npx ts-node prisma/seed.ts
 */

import { PrismaClient } from "@prisma/client";
import bcrypt from "bcrypt";

const prisma = new PrismaClient();

async function main() {
  console.log("Seeding Summit Builders LLC demo data...\n");

  // ═══════════════════════════════════════════════════════════
  // 1. Organization + User
  // ═══════════════════════════════════════════════════════════

  const org = await prisma.organization.create({
    data: {
      name: "Summit Builders LLC",
      industry: "Electrical Subcontractor",
      annualRevenueBand: "$2M-$5M",
    },
  });
  console.log(`  Organization: ${org.name} (${org.id})`);

  const hashedPassword = await bcrypt.hash(process.env.SEED_DEMO_PASSWORD ?? "changeme-dev-only", 10);

  const admin = await prisma.user.create({
    data: {
      organizationId: org.id,
      email: "jb@summitbuilders.example",
      hashedPassword,
      role: "admin",
      firstName: "Sam",
      lastName: "Rivera",
    },
  });
  console.log(`  Admin user: ${admin.email}`);

  const foreman = await prisma.user.create({
    data: {
      organizationId: org.id,
      email: "mike@summitbuilders.example",
      hashedPassword,
      role: "member",
      firstName: "Chris",
      lastName: "Delgado",
    },
  });
  console.log(`  Foreman user: ${foreman.email}`);

  console.log(
    "\nMinimal seed complete (organization + users). " +
    "Demo projects, estimates, bids and substrate events are omitted from the public repository — see README."
  );
}

main()
  .then(async () => {
    await prisma.$disconnect();
  })
  .catch(async (e) => {
    console.error(e);
    await prisma.$disconnect();
    process.exit(1);
  });
