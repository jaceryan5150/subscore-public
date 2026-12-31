/**
 * S3 Storage Service
 * AWS S3 implementation of the StorageService interface
 * Handles file uploads, downloads, and management in S3
 */

import {
  S3Client,
  PutObjectCommand,
  GetObjectCommand,
  HeadObjectCommand,
  DeleteObjectCommand,
} from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import type {
  StorageService,
  UploadedFile,
  StorageResult,
} from "./storageService";

// Environment configuration
const AWS_REGION = process.env.AWS_REGION || "us-east-1";
const AWS_ACCESS_KEY_ID = process.env.AWS_ACCESS_KEY_ID || "";
const AWS_SECRET_ACCESS_KEY = process.env.AWS_SECRET_ACCESS_KEY || "";
const S3_BUCKET_NAME = process.env.S3_BUCKET_NAME || "";
const S3_ENDPOINT = process.env.S3_ENDPOINT || "";

export class S3StorageService implements StorageService {
  private s3Client: S3Client;
  private bucketName: string;

  constructor() {
    // Validate required environment variables
    if (!S3_BUCKET_NAME) {
      throw new Error("S3_BUCKET_NAME environment variable is required");
    }

    if (!AWS_ACCESS_KEY_ID || !AWS_SECRET_ACCESS_KEY) {
      console.warn(
        "[S3Storage] AWS credentials not configured. S3 operations will fail.",
      );
    }

    this.bucketName = S3_BUCKET_NAME;
    this.s3Client = new S3Client({
      region: AWS_REGION,
      ...(S3_ENDPOINT && { endpoint: S3_ENDPOINT }),
      ...(S3_ENDPOINT && { forcePathStyle: true }),
      credentials:
        AWS_ACCESS_KEY_ID && AWS_SECRET_ACCESS_KEY
          ? {
              accessKeyId: AWS_ACCESS_KEY_ID,
              secretAccessKey: AWS_SECRET_ACCESS_KEY,
            }
          : undefined,
    });

    console.log(
      `[S3Storage] Initialized with bucket: ${this.bucketName}, region: ${AWS_REGION}${S3_ENDPOINT ? `, endpoint: ${S3_ENDPOINT}` : ""}`,
    );
  }

  /**
   * Generate S3 key for a file
   * Format: {organizationId}/contracts/{timestamp}-{filename}
   */
  private generateFileKey(organizationId: string, filename: string): string {
    const timestamp = Date.now();
    const sanitizedFilename = filename.replace(/[^a-zA-Z0-9.-]/g, "_");
    return `${organizationId}/contracts/${timestamp}-${sanitizedFilename}`;
  }

  /**
   * Upload a file to S3
   */
  async uploadFile(
    file: UploadedFile,
    organizationId: string,
  ): Promise<StorageResult> {
    try {
      const fileKey = this.generateFileKey(organizationId, file.originalname);

      // Ensure we have a buffer
      if (!file.buffer) {
        throw new Error("File buffer is required for S3 upload");
      }

      console.log(
        `[S3Storage] Uploading file to s3://${this.bucketName}/${fileKey} (${file.size} bytes)`,
      );

      const putCommand = new PutObjectCommand({
        Bucket: this.bucketName,
        Key: fileKey,
        Body: file.buffer,
        ContentType: file.mimetype,
        Metadata: {
          originalname: file.originalname,
          organizationId: organizationId,
          uploadedAt: new Date().toISOString(),
        },
      });

      await this.s3Client.send(putCommand);

      console.log(`[S3Storage] File uploaded successfully: ${fileKey}`);

      // Generate storage URL (supports both S3 and R2/custom endpoints)
      const filePath = S3_ENDPOINT
        ? `${S3_ENDPOINT}/${this.bucketName}/${fileKey}`
        : `https://${this.bucketName}.s3.${AWS_REGION}.amazonaws.com/${fileKey}`;

      return {
        fileKey,
        filePath,
        size: file.size,
        mimeType: file.mimetype,
        originalName: file.originalname,
      };
    } catch (error) {
      console.error(`[S3Storage] Upload failed:`, error);
      throw new Error(
        `Failed to upload file to S3: ${error instanceof Error ? error.message : "Unknown error"}`,
      );
    }
  }

  /**
   * Download a file from S3
   * Note: For large files, consider using presigned URLs instead
   */
  async downloadFile(fileKey: string): Promise<Buffer> {
    try {
      console.log(
        `[S3Storage] Downloading file from s3://${this.bucketName}/${fileKey}`,
      );

      const getCommand = new GetObjectCommand({
        Bucket: this.bucketName,
        Key: fileKey,
      });

      const response = await this.s3Client.send(getCommand);

      if (!response.Body) {
        throw new Error("Empty response body from S3");
      }

      // Convert stream to buffer
      const chunks: Uint8Array[] = [];
      const stream = response.Body as AsyncIterable<Uint8Array>;
      for await (const chunk of stream) {
        chunks.push(chunk);
      }
      const buffer = Buffer.concat(chunks);

      console.log(`[S3Storage] File downloaded: ${buffer.length} bytes`);
      return buffer;
    } catch (error) {
      console.error(`[S3Storage] Download failed:`, error);
      throw new Error(
        `Failed to download file from S3: ${error instanceof Error ? error.message : "Unknown error"}`,
      );
    }
  }

  /**
   * Generate a presigned URL for direct file access
   * Useful for large files to avoid downloading through the backend
   */
  async getPresignedDownloadUrl(
    fileKey: string,
    expiresIn: number = 3600,
  ): Promise<string> {
    try {
      const getCommand = new GetObjectCommand({
        Bucket: this.bucketName,
        Key: fileKey,
      });

      const url = await getSignedUrl(this.s3Client, getCommand, {
        expiresIn,
      });

      console.log(
        `[S3Storage] Generated presigned URL for ${fileKey} (expires in ${expiresIn}s)`,
      );
      return url;
    } catch (error) {
      console.error(`[S3Storage] Failed to generate presigned URL:`, error);
      throw new Error(
        `Failed to generate presigned URL: ${error instanceof Error ? error.message : "Unknown error"}`,
      );
    }
  }

  /**
   * Delete a file from S3
   */
  async deleteFile(fileKey: string): Promise<void> {
    try {
      console.log(
        `[S3Storage] Deleting file from s3://${this.bucketName}/${fileKey}`,
      );

      const deleteCommand = new DeleteObjectCommand({
        Bucket: this.bucketName,
        Key: fileKey,
      });

      await this.s3Client.send(deleteCommand);

      console.log(`[S3Storage] File deleted successfully: ${fileKey}`);
    } catch (error) {
      console.error(`[S3Storage] Delete failed:`, error);
      throw new Error(
        `Failed to delete file from S3: ${error instanceof Error ? error.message : "Unknown error"}`,
      );
    }
  }

  /**
   * Get file metadata from S3
   */
  async getFileMetadata(fileKey: string): Promise<{
    size: number;
    mimeType: string;
    lastModified: Date;
  }> {
    try {
      console.log(
        `[S3Storage] Getting metadata for s3://${this.bucketName}/${fileKey}`,
      );

      const headCommand = new HeadObjectCommand({
        Bucket: this.bucketName,
        Key: fileKey,
      });

      const response = await this.s3Client.send(headCommand);

      return {
        size: response.ContentLength || 0,
        mimeType: response.ContentType || "application/octet-stream",
        lastModified: response.LastModified || new Date(),
      };
    } catch (error) {
      console.error(`[S3Storage] Failed to get metadata:`, error);
      throw new Error(
        `Failed to get file metadata from S3: ${error instanceof Error ? error.message : "Unknown error"}`,
      );
    }
  }

  /**
   * Check if file exists in S3
   */
  async fileExists(fileKey: string): Promise<boolean> {
    try {
      await this.getFileMetadata(fileKey);
      return true;
    } catch (error) {
      // If error is 404, file doesn't exist
      if (
        error instanceof Error &&
        (error.name === "NoSuchKey" || error.name === "NotFound")
      ) {
        return false;
      }
      // Re-throw other errors
      throw error;
    }
  }
}

// Singleton instance
let s3StorageInstance: S3StorageService | null = null;

/**
 * Get singleton S3 storage service instance
 */
export function getS3StorageService(): S3StorageService {
  if (!s3StorageInstance) {
    s3StorageInstance = new S3StorageService();
  }
  return s3StorageInstance;
}

export const s3StorageService = getS3StorageService();
