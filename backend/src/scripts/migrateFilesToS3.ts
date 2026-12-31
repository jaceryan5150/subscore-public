/**
 * Migration Script: Local Files → S3
 * Migrates existing local contract files to AWS S3 storage
 *
 * Usage:
 *   npm run migrate:s3           # Migrate all files
 *   npm run migrate:s3 -- --dry-run    # Preview without making changes
 *   npm run migrate:s3 -- --org ORG_ID # Migrate specific organization
 */

import fs from "fs/promises";
import path from "path";
import prisma from "../db/client";
import { s3StorageService } from "../services/storage/s3StorageService";

// Configuration
const UPLOADS_DIR = process.env.STORAGE_LOCAL_PATH || "./uploads";
const DRY_RUN = process.argv.includes("--dry-run");
const TARGET_ORG = process.argv
  .find((arg) => arg.startsWith("--org="))
  ?.split("=")[1];

interface MigrationResult {
  success: number;
  failed: number;
  skipped: number;
  errors: Array<{ file: string; error: string }>;
}

/**
 * Main migration function
 */
async function migrateFilesToS3(): Promise<void> {
  console.log("=".repeat(60));
  console.log("🚀 S3 Migration Script");
  console.log("=".repeat(60));
  console.log(`Mode: ${DRY_RUN ? "DRY RUN (no changes)" : "LIVE MIGRATION"}`);
  console.log(`Uploads Directory: ${UPLOADS_DIR}`);
  if (TARGET_ORG) {
    console.log(`Target Organization: ${TARGET_ORG}`);
  }
  console.log("=".repeat(60));
  console.log("");

  const result: MigrationResult = {
    success: 0,
    failed: 0,
    skipped: 0,
    errors: [],
  };

  try {
    // Step 1: Get all contracts from database that use local storage
    console.log("📊 Step 1: Fetching contracts from database...");
    const contracts = await prisma.contract.findMany({
      where: {
        // Find contracts with local file paths (not S3 URLs)
        sourceFileUrl: {
          not: {
            startsWith: "https://",
          },
        },
        ...(TARGET_ORG ? { organizationId: TARGET_ORG } : {}),
      },
      select: {
        id: true,
        sourceFileUrl: true,
        organizationId: true,
        title: true,
      },
    });

    console.log(`   Found ${contracts.length} contracts with local files\n`);

    if (contracts.length === 0) {
      console.log(
        "✅ No files to migrate. All contracts are already using S3!\n",
      );
      return;
    }

    // Step 2: Migrate each contract file
    console.log("📤 Step 2: Migrating files to S3...\n");

    for (let i = 0; i < contracts.length; i++) {
      const contract = contracts[i];
      const progress = `[${i + 1}/${contracts.length}]`;

      console.log(`${progress} Processing: ${contract.title}`);
      console.log(`   ID: ${contract.id}`);
      console.log(`   Local path: ${contract.sourceFileUrl}`);

      try {
        // Construct absolute file path
        const localFilePath = path.join(
          process.cwd(),
          contract.sourceFileUrl.startsWith("./")
            ? contract.sourceFileUrl.slice(2)
            : contract.sourceFileUrl,
        );

        // Check if file exists
        try {
          await fs.access(localFilePath);
          // eslint-disable-next-line @typescript-eslint/no-unused-vars
        } catch (_error) {
          console.log(`   ⚠️  Local file not found, skipping...`);
          result.skipped++;
          console.log("");
          continue;
        }

        // Read file stats and content
        const stats = await fs.stat(localFilePath);
        const fileBuffer = await fs.readFile(localFilePath);

        // Extract filename from path
        const filename = path.basename(localFilePath);

        // Determine mime type from extension
        const ext = path.extname(filename).toLowerCase();
        const mimeType =
          ext === ".pdf"
            ? "application/pdf"
            : ext === ".docx"
              ? "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
              : ext === ".doc"
                ? "application/msword"
                : "application/octet-stream";

        console.log(`   Size: ${(stats.size / 1024).toFixed(2)} KB`);
        console.log(`   Type: ${mimeType}`);

        if (DRY_RUN) {
          console.log(`   🔍 DRY RUN: Would upload to S3 and update database`);
          result.success++;
        } else {
          // Upload to S3
          const uploadResult = await s3StorageService.uploadFile(
            {
              fieldname: "file",
              originalname: filename,
              encoding: "7bit",
              mimetype: mimeType,
              size: stats.size,
              buffer: fileBuffer,
            },
            contract.organizationId,
          );

          console.log(`   ✅ Uploaded to S3: ${uploadResult.fileKey}`);

          // Update database with S3 URL
          await prisma.contract.update({
            where: { id: contract.id },
            data: {
              sourceFileUrl: uploadResult.filePath,
            },
          });

          console.log(`   ✅ Database updated with S3 URL`);
          result.success++;
        }

        console.log("");
      } catch (error) {
        console.log(
          `   ❌ Error: ${error instanceof Error ? error.message : "Unknown error"}`,
        );
        result.failed++;
        result.errors.push({
          file: contract.sourceFileUrl,
          error: error instanceof Error ? error.message : "Unknown error",
        });
        console.log("");
      }
    }

    // Step 3: Summary
    console.log("=".repeat(60));
    console.log("📋 Migration Summary");
    console.log("=".repeat(60));
    console.log(`✅ Successfully migrated: ${result.success}`);
    console.log(`⚠️  Skipped (file not found): ${result.skipped}`);
    console.log(`❌ Failed: ${result.failed}`);
    console.log("");

    if (result.errors.length > 0) {
      console.log("Errors:");
      result.errors.forEach((err, index) => {
        console.log(`  ${index + 1}. ${err.file}`);
        console.log(`     ${err.error}`);
      });
      console.log("");
    }

    if (DRY_RUN) {
      console.log("🔍 This was a DRY RUN. No changes were made.");
      console.log("   Run without --dry-run to perform actual migration.");
    } else if (result.success > 0) {
      console.log("✅ Migration completed successfully!");
      console.log("");
      console.log("⚠️  IMPORTANT: Local files have NOT been deleted.");
      console.log("   Verify all files work correctly in production,");
      console.log("   then manually delete the uploads directory.");
    }

    console.log("=".repeat(60));
  } catch (error) {
    console.error("\n❌ Migration failed:", error);
    throw error;
  } finally {
    await prisma.$disconnect();
  }
}

// Run migration
migrateFilesToS3()
  .then(() => {
    process.exit(0);
  })
  .catch((error) => {
    console.error("Fatal error:", error);
    process.exit(1);
  });
