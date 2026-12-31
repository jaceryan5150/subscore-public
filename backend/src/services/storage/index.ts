/**
 * Storage Service Entry Point
 * Exports the configured storage service based on environment
 *
 * Environment Variables:
 * - STORAGE_TYPE: "local" | "s3" (default: "local")
 * - For S3:
 *   - AWS_REGION: AWS region (default: "us-east-1")
 *   - AWS_ACCESS_KEY_ID: AWS access key
 *   - AWS_SECRET_ACCESS_KEY: AWS secret key
 *   - S3_BUCKET_NAME: S3 bucket name (required)
 */

import type { StorageService } from "./storageService";
import { localStorageService } from "./localStorageService";

const STORAGE_TYPE = process.env.STORAGE_TYPE || "local";

// Lazy-load S3 only when needed — avoids constructor throw when STORAGE_TYPE=local
function getStorageService(): StorageService {
  if (STORAGE_TYPE === "s3") {
    // Dynamic require to avoid eager initialization
    const { s3StorageService } = require("./s3StorageService");
    return s3StorageService;
  }
  return localStorageService;
}

export const storageService = getStorageService();

console.log(`[Storage] Using ${STORAGE_TYPE} storage service`);

// Re-export types
export type {
  StorageService,
  StorageResult,
  UploadedFile,
} from "./storageService";
