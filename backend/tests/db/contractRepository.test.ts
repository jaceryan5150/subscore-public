/**
 * Contract Repository Tests
 * Integration tests for contract CRUD operations
 */

import { contractRepository } from "../../src/db/repositories";
import {
  setupTestDatabase,
  teardownTestDatabase,
  createTestOrganization,
  createTestUser,
} from "./setup";

describe("ContractRepository", () => {
  let organizationId: string;
  let userId: string;

  beforeAll(async () => {
    await setupTestDatabase();
  });

  afterAll(async () => {
    await teardownTestDatabase();
  });

  beforeEach(async () => {
    const org = await createTestOrganization("Test Construction Co");
    organizationId = org.id;

    const user = await createTestUser(organizationId, "contractor@example.com");
    userId = user.id;
  });

  describe("create", () => {
    it("should create a new contract", async () => {
      const contractData = {
        organizationId,
        uploadedByUserId: userId,
        title: "Test Contract",
        gcName: "General Contractor LLC",
        projectName: "Hospital Renovation",
        sourceFileUrl: "/storage/test-contract.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 1024000,
      };

      const contract = await contractRepository.create(contractData);

      expect(contract).toBeDefined();
      expect(contract.id).toBeDefined();
      expect(contract.title).toBe("Test Contract");
      expect(contract.status).toBe("not_started");
      expect(contract.gcName).toBe("General Contractor LLC");
    });

    it("should set default status to not_started", async () => {
      const contract = await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Another Contract",
        sourceFileUrl: "/storage/contract2.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 2048000,
      });

      expect(contract.status).toBe("not_started");
    });
  });

  describe("findById", () => {
    it("should find contract by ID", async () => {
      const created = await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Findable Contract",
        sourceFileUrl: "/storage/findable.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 512000,
      });

      const found = await contractRepository.findById(created.id);

      expect(found).toBeDefined();
      expect(found?.id).toBe(created.id);
      expect(found?.title).toBe("Findable Contract");
    });

    it("should return null for non-existent ID", async () => {
      const found = await contractRepository.findById(
        "00000000-0000-0000-0000-000000000000"
      );
      expect(found).toBeNull();
    });
  });

  describe("findByIdForOrg", () => {
    it("should find contract for correct organization", async () => {
      const contract = await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Org-Scoped Contract",
        sourceFileUrl: "/storage/org-scoped.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 768000,
      });

      const found = await contractRepository.findByIdForOrg(
        contract.id,
        organizationId
      );

      expect(found).toBeDefined();
      expect(found?.id).toBe(contract.id);
    });

    it("should return null for wrong organization", async () => {
      const contract = await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Org-Scoped Contract",
        sourceFileUrl: "/storage/org-scoped.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 768000,
      });

      const found = await contractRepository.findByIdForOrg(
        contract.id,
        "wrong-org-id"
      );

      expect(found).toBeNull();
    });
  });

  describe("list", () => {
    beforeEach(async () => {
      // Create multiple contracts
      await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Contract 1",
        sourceFileUrl: "/storage/1.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 100000,
      });

      await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Contract 2",
        sourceFileUrl: "/storage/2.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 200000,
      });
    });

    it("should list contracts for organization", async () => {
      const result = await contractRepository.list({ organizationId });

      expect(result.total).toBeGreaterThanOrEqual(2);
      expect(result.contracts.length).toBeGreaterThanOrEqual(2);
    });

    it("should respect pagination", async () => {
      const result = await contractRepository.list({
        organizationId,
        limit: 1,
        offset: 0,
      });

      expect(result.contracts.length).toBe(1);
      expect(result.total).toBeGreaterThanOrEqual(2);
    });

    it("should filter by status", async () => {
      const result = await contractRepository.list({
        organizationId,
        status: "not_started",
      });

      result.contracts.forEach((contract) => {
        expect(contract.status).toBe("not_started");
      });
    });
  });

  describe("update", () => {
    it("should update contract fields", async () => {
      const contract = await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Original Title",
        sourceFileUrl: "/storage/original.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 300000,
      });

      const updated = await contractRepository.update(contract.id, {
        title: "Updated Title",
        gcName: "New GC Name",
      });

      expect(updated.title).toBe("Updated Title");
      expect(updated.gcName).toBe("New GC Name");
    });
  });

  describe("updateStatus", () => {
    it("should update contract status", async () => {
      const contract = await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "Status Test",
        sourceFileUrl: "/storage/status.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 400000,
      });

      const updated = await contractRepository.updateStatus(
        contract.id,
        "in_progress"
      );

      expect(updated.status).toBe("in_progress");
    });
  });

  describe("delete", () => {
    it("should delete contract", async () => {
      const contract = await contractRepository.create({
        organizationId,
        uploadedByUserId: userId,
        title: "To Delete",
        sourceFileUrl: "/storage/delete.pdf",
        fileType: "application/pdf",
        fileSizeBytes: 500000,
      });

      await contractRepository.delete(contract.id);

      const found = await contractRepository.findById(contract.id);
      expect(found).toBeNull();
    });
  });
});
