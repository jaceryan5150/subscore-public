/**
 * Storage Service Interface
 * Abstraction for file storage (local, S3, etc.)
 */

export interface UploadedFile {
  fieldname: string;
  originalname: string;
  encoding: string;
  mimetype: string;
  size: number;
  buffer?: Buffer;
  path?: string;
}

export interface StorageResult {
  fileKey: string; // Unique identifier for the file
  filePath: string; // Storage path (URL for S3, file path for local)
  size: number;
  mimeType: string;
  originalName: string;
}

export interface StorageService {
  /**
   * Upload a file to storage
   */
  uploadFile(file: UploadedFile, organizationId: string): Promise<StorageResult>;

  /**
   * Download a file from storage
   */
  downloadFile(fileKey: string): Promise<Buffer>;

  /**
   * Delete a file from storage
   */
  deleteFile(fileKey: string): Promise<void>;

  /**
   * Get file metadata
   */
  getFileMetadata(fileKey: string): Promise<{
    size: number;
    mimeType: string;
    lastModified: Date;
  }>;

  /**
   * Check if file exists
   */
  fileExists(fileKey: string): Promise<boolean>;
}
