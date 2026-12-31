/**
 * Storage Service Tests
 * Tests local and S3 storage implementations
 */

import { localStorageService } from "../../src/services/storage/localStorageService";
import type { UploadedFile } from "../../src/services/storage/storageService";

describe("Local Storage Service", () => {
  const testOrganizationId = "test-org-123";
  const mockFile: UploadedFile = {
    fieldname: "file",
    originalname: "test-document.pdf",
    encoding: "7bit",
    mimetype: "application/pdf",
    buffer: Buffer.from("Test PDF content"),
    size: 16,
  };

  describe("File Upload", () => {
    it("should successfully upload a file", async () => {
      const result = await localStorageService.uploadFile(
        mockFile,
        testOrganizationId,
      );

      expect(result).toHaveProperty("fileKey");
      expect(result).toHaveProperty("filePath");
      expect(result.size).toBe(mockFile.size);
      expect(result.mimeType).toBe(mockFile.mimetype);
      expect(result.originalName).toBe(mockFile.originalname);
      expect(result.fileKey).toContain(testOrganizationId);
      expect(result.fileKey).toContain("test-document.pdf");
    });

    it("should generate unique file keys for same filename", async () => {
      const result1 = await localStorageService.uploadFile(
        mockFile,
        testOrganizationId,
      );

      // Wait a moment to ensure different timestamp
      await new Promise((resolve) => setTimeout(resolve, 10));

      const result2 = await localStorageService.uploadFile(
        mockFile,
        testOrganizationId,
      );

      expect(result1.fileKey).not.toBe(result2.fileKey);
    });

    it("should handle files with special characters in filename", async () => {
      const specialFile: UploadedFile = {
        ...mockFile,
        originalname: "test file (with) [special] chars!.pdf",
      };

      const result = await localStorageService.uploadFile(
        specialFile,
        testOrganizationId,
      );

      expect(result.fileKey).toBeDefined();
      // Special characters should be sanitized
      expect(result.fileKey).not.toContain("(");
      expect(result.fileKey).not.toContain(")");
      expect(result.fileKey).not.toContain("[");
      expect(result.fileKey).not.toContain("]");
    });

    it("should organize files by organization ID", async () => {
      const org1 = "org-1";
      const org2 = "org-2";

      const result1 = await localStorageService.uploadFile(mockFile, org1);
      const result2 = await localStorageService.uploadFile(mockFile, org2);

      expect(result1.fileKey).toContain(org1);
      expect(result2.fileKey).toContain(org2);
      expect(result1.fileKey).not.toContain(org2);
      expect(result2.fileKey).not.toContain(org1);
    });
  });

  describe("File Download", () => {
    it("should download an uploaded file", async () => {
      // Upload a file
      const uploadResult = await localStorageService.uploadFile(
        mockFile,
        testOrganizationId,
      );

      // Download it back
      const downloadedBuffer = await localStorageService.downloadFile(
        uploadResult.fileKey,
      );

      expect(downloadedBuffer).toBeInstanceOf(Buffer);
      expect(downloadedBuffer.toString()).toBe(mockFile.buffer.toString());
    });

    it("should throw error for non-existent file", async () => {
      const nonExistentKey = "non-existent/file.pdf";

      await expect(
        localStorageService.downloadFile(nonExistentKey),
      ).rejects.toThrow();
    });
  });

  describe("File Existence Check", () => {
    it("should return true for existing file", async () => {
      const uploadResult = await localStorageService.uploadFile(
        mockFile,
        testOrganizationId,
      );

      const exists = await localStorageService.fileExists(uploadResult.fileKey);

      expect(exists).toBe(true);
    });

    it("should return false for non-existent file", async () => {
      const exists = await localStorageService.fileExists(
        "non-existent/file.pdf",
      );

      expect(exists).toBe(false);
    });
  });

  describe("File Metadata", () => {
    it("should retrieve file metadata", async () => {
      const uploadResult = await localStorageService.uploadFile(
        mockFile,
        testOrganizationId,
      );

      const metadata = await localStorageService.getFileMetadata(
        uploadResult.fileKey,
      );

      expect(metadata).toHaveProperty("size");
      expect(metadata).toHaveProperty("mimeType");
      expect(metadata).toHaveProperty("lastModified");
      expect(metadata.size).toBe(mockFile.size);
      expect(metadata.mimeType).toBe(mockFile.mimetype);
      expect(metadata.lastModified).toBeInstanceOf(Date);
    });

    it("should throw error for non-existent file metadata", async () => {
      await expect(
        localStorageService.getFileMetadata("non-existent/file.pdf"),
      ).rejects.toThrow();
    });
  });

  describe("File Deletion", () => {
    it("should successfully delete a file", async () => {
      const uploadResult = await localStorageService.uploadFile(
        mockFile,
        testOrganizationId,
      );

      // Verify file exists
      expect(await localStorageService.fileExists(uploadResult.fileKey)).toBe(
        true,
      );

      // Delete file
      await localStorageService.deleteFile(uploadResult.fileKey);

      // Verify file no longer exists
      expect(await localStorageService.fileExists(uploadResult.fileKey)).toBe(
        false,
      );
    });

    it("should handle deletion of non-existent file gracefully", async () => {
      // Should not throw error when deleting non-existent file
      await expect(
        localStorageService.deleteFile("non-existent/file.pdf"),
      ).resolves.not.toThrow();
    });
  });

  describe("File Size Limits", () => {
    it("should handle small files", async () => {
      const smallFile: UploadedFile = {
        ...mockFile,
        buffer: Buffer.from("x"),
        size: 1,
      };

      const result = await localStorageService.uploadFile(
        smallFile,
        testOrganizationId,
      );

      expect(result.size).toBe(1);
    });

    it("should handle large files", async () => {
      // Create a 1MB buffer
      const largeBuffer = Buffer.alloc(1024 * 1024, "x");
      const largeFile: UploadedFile = {
        ...mockFile,
        buffer: largeBuffer,
        size: largeBuffer.length,
      };

      const result = await localStorageService.uploadFile(
        largeFile,
        testOrganizationId,
      );

      expect(result.size).toBe(1024 * 1024);

      // Clean up
      await localStorageService.deleteFile(result.fileKey);
    });
  });

  describe("Concurrent Operations", () => {
    it("should handle multiple uploads concurrently", async () => {
      const uploads = Array(5)
        .fill(null)
        .map((_, i) => {
          const file: UploadedFile = {
            ...mockFile,
            originalname: `test-${i}.pdf`,
          };
          return localStorageService.uploadFile(file, testOrganizationId);
        });

      const results = await Promise.all(uploads);

      expect(results).toHaveLength(5);
      results.forEach((result, i) => {
        expect(result.originalName).toBe(`test-${i}.pdf`);
        expect(result.fileKey).toBeDefined();
      });

      // Clean up
      await Promise.all(
        results.map((r) => localStorageService.deleteFile(r.fileKey)),
      );
    });
  });
});
