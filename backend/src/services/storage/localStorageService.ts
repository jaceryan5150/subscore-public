/**
 * Local File Storage Service
 * Development implementation that stores files on local filesystem
 */

import fs from "fs/promises";
import path from "path";
import { v4 as uuidv4 } from "uuid";
import type {
  StorageService,
  UploadedFile,
  StorageResult,
} from "./storageService";
import { ensureCleanBuffer } from "../security/malwareScanner";

const UPLOAD_DIR = process.env.UPLOAD_DIR || path.join(process.cwd(), "uploads");

export class LocalStorageService implements StorageService {
  private uploadDir: string;

  constructor(uploadDir: string = UPLOAD_DIR) {
    this.uploadDir = uploadDir;
  }

  /**
   * Initialize storage directory
   */
  async initialize(): Promise<void> {
    try {
      await fs.access(this.uploadDir);
    } catch {
      await fs.mkdir(this.uploadDir, { recursive: true });
    }
  }

  /**
   * Upload file to local storage
   */
  async uploadFile(
    file: UploadedFile,
    organizationId: string
  ): Promise<StorageResult> {
    await this.initialize();

    // Generate unique file key
    const fileExtension = path.extname(file.originalname);
    const fileKey = `${organizationId}/${uuidv4()}${fileExtension}`;
    const filePath = path.join(this.uploadDir, fileKey);

    // Create organization directory if it doesn't exist
    const orgDir = path.join(this.uploadDir, organizationId);
    try {
      await fs.access(orgDir);
    } catch {
      await fs.mkdir(orgDir, { recursive: true });
    }

    const cleanBuffer = await ensureCleanBuffer(file);

    // Write file to disk
    await fs.writeFile(filePath, cleanBuffer);

    return {
      fileKey,
      filePath,
      size: file.size,
      mimeType: file.mimetype,
      originalName: file.originalname,
    };
  }

  /**
   * Download file from local storage
   */
  async downloadFile(fileKey: string): Promise<Buffer> {
    const filePath = path.join(this.uploadDir, fileKey);

    try {
      return await fs.readFile(filePath);
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === "ENOENT") {
        throw new Error(`File not found: ${fileKey}`);
      }
      throw error;
    }
  }

  /**
   * Delete file from local storage
   */
  async deleteFile(fileKey: string): Promise<void> {
    const filePath = path.join(this.uploadDir, fileKey);

    try {
      await fs.unlink(filePath);
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === "ENOENT") {
        // File doesn't exist, that's fine
        return;
      }
      throw error;
    }
  }

  /**
   * Get file metadata
   */
  async getFileMetadata(fileKey: string): Promise<{
    size: number;
    mimeType: string;
    lastModified: Date;
  }> {
    const filePath = path.join(this.uploadDir, fileKey);

    try {
      const stats = await fs.stat(filePath);

      // Infer mime type from extension
      const ext = path.extname(fileKey).toLowerCase();
      const mimeType = this.getMimeType(ext);

      return {
        size: stats.size,
        mimeType,
        lastModified: stats.mtime,
      };
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === "ENOENT") {
        throw new Error(`File not found: ${fileKey}`);
      }
      throw error;
    }
  }

  /**
   * Check if file exists
   */
  async fileExists(fileKey: string): Promise<boolean> {
    const filePath = path.join(this.uploadDir, fileKey);

    try {
      await fs.access(filePath);
      return true;
    } catch {
      return false;
    }
  }

  /**
   * Get MIME type from extension
   */
  private getMimeType(ext: string): string {
    const mimeTypes: Record<string, string> = {
      ".pdf": "application/pdf",
      ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
      ".doc": "application/msword",
      ".txt": "text/plain",
    };
    return mimeTypes[ext] || "application/octet-stream";
  }
}

// Export singleton instance
export const localStorageService = new LocalStorageService();
