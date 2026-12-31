/**
 * Contracts API Integration Tests
 * Tests all contract-related endpoints with authentication
 */

import request from "supertest";
import app from "../../src/app";
import prisma from "../../src/db/client";
import { generateTestToken, createMockPDFBuffer } from "../utils/testHelpers";

describe("Contracts API", () => {
  let authToken: string;
  let userId: string;
  let organizationId: string;

  beforeAll(async () => {
    // Clean up test data
    await prisma.clause.deleteMany({});
    await prisma.analysis.deleteMany({});
    await prisma.contract.deleteMany({});
    await prisma.organization.deleteMany({});
    await prisma.user.deleteMany({});

    // Create test organization
    const organization = await prisma.organization.create({
      data: {
        name: "Test Organization",
      },
    });
    organizationId = organization.id;

    // Create test user
    const user = await prisma.user.create({
      data: {
        email: "test@example.com",
        hashedPassword: "hashed_password",
        firstName: "Test",
        lastName: "User",
        role: "admin",
        organizationId,
      },
    });
    userId = user.id;

    // Generate auth token
    authToken = generateTestToken({
      userId,
      organizationId,
      email: user.email,
      role: user.role,
    });
  });

  afterAll(async () => {
    // Clean up
    await prisma.clause.deleteMany({});
    await prisma.analysis.deleteMany({});
    await prisma.contract.deleteMany({});
    await prisma.organization.deleteMany({});
    await prisma.user.deleteMany({});
    await prisma.$disconnect();
  });

  describe("POST /api/contracts", () => {
    it("should reject requests without authentication", async () => {
      const response = await request(app)
        .post("/api/contracts")
        .attach("file", createMockPDFBuffer(), "test.pdf");

      expect(response.status).toBe(401);
    });

    it("should reject requests with invalid file type", async () => {
      const response = await request(app)
        .post("/api/contracts")
        .set("Authorization", `Bearer ${authToken}`)
        .attach("file", Buffer.from("test"), "test.txt");

      expect(response.status).toBe(400);
    });

    it("should successfully upload a PDF contract", async () => {
      const response = await request(app)
        .post("/api/contracts")
        .set("Authorization", `Bearer ${authToken}`)
        .field("title", "Test Contract Upload")
        .field("gcName", "General Contractor LLC")
        .field("projectName", "Test Project")
        .attach("file", createMockPDFBuffer(), "test-contract.pdf");

      expect(response.status).toBe(201);
      expect(response.body).toHaveProperty("contract");
      expect(response.body.contract).toMatchObject({
        title: "Test Contract Upload",
        gcName: "General Contractor LLC",
        projectName: "Test Project",
        fileType: "application/pdf",
        status: "pending",
        organizationId,
      });
      expect(response.body.contract).toHaveProperty("id");
      expect(response.body.contract).toHaveProperty("sourceFileUrl");
    });
  });

  describe("GET /api/contracts", () => {
    beforeAll(async () => {
      // Create test contract
      await prisma.contract.create({
        data: {
          title: "Test List Contract",
          sourceFileUrl: "/uploads/test.pdf",
          fileType: "application/pdf",
          fileSizeBytes: 50000,
          status: "pending",
          organizationId,
          uploadedByUserId: userId,
        },
      });
    });

    it("should reject requests without authentication", async () => {
      const response = await request(app).get("/api/contracts");
      expect(response.status).toBe(401);
    });

    it("should list contracts for authenticated user's organization", async () => {
      const response = await request(app)
        .get("/api/contracts")
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body).toHaveProperty("contracts");
      expect(Array.isArray(response.body.contracts)).toBe(true);
      expect(response.body.contracts.length).toBeGreaterThan(0);
      expect(response.body).toHaveProperty("totalCount");
      expect(response.body).toHaveProperty("page");
      expect(response.body).toHaveProperty("pageSize");
    });

    it("should support pagination", async () => {
      const response = await request(app)
        .get("/api/contracts?page=1&pageSize=5")
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body.page).toBe(1);
      expect(response.body.pageSize).toBe(5);
    });

    it("should support filtering by status", async () => {
      const response = await request(app)
        .get("/api/contracts?status=pending")
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(
        response.body.contracts.every(
          (c: { status: string }) => c.status === "pending",
        ),
      ).toBe(true);
    });
  });

  describe("GET /api/contracts/:id", () => {
    let contractId: string;

    beforeAll(async () => {
      const contract = await prisma.contract.create({
        data: {
          title: "Test Get Contract",
          sourceFileUrl: "/uploads/test.pdf",
          fileType: "application/pdf",
          fileSizeBytes: 50000,
          status: "pending",
          organizationId,
          uploadedByUserId: userId,
        },
      });
      contractId = contract.id;
    });

    it("should reject requests without authentication", async () => {
      const response = await request(app).get(`/api/contracts/${contractId}`);
      expect(response.status).toBe(401);
    });

    it("should return 404 for non-existent contract", async () => {
      const fakeId = "00000000-0000-0000-0000-000000000000";
      const response = await request(app)
        .get(`/api/contracts/${fakeId}`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(404);
    });

    it("should return contract details", async () => {
      const response = await request(app)
        .get(`/api/contracts/${contractId}`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body).toHaveProperty("contract");
      expect(response.body.contract).toMatchObject({
        id: contractId,
        title: "Test Get Contract",
        status: "pending",
        organizationId,
      });
    });
  });

  describe("DELETE /api/contracts/:id", () => {
    let contractId: string;

    beforeEach(async () => {
      const contract = await prisma.contract.create({
        data: {
          title: "Test Delete Contract",
          sourceFileUrl: "/uploads/test.pdf",
          fileType: "application/pdf",
          fileSizeBytes: 50000,
          status: "pending",
          organizationId,
          uploadedByUserId: userId,
        },
      });
      contractId = contract.id;
    });

    it("should reject requests without authentication", async () => {
      const response = await request(app).delete(
        `/api/contracts/${contractId}`,
      );
      expect(response.status).toBe(401);
    });

    it("should successfully delete a contract", async () => {
      const response = await request(app)
        .delete(`/api/contracts/${contractId}`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body).toHaveProperty("message");

      // Verify contract is deleted
      const deletedContract = await prisma.contract.findUnique({
        where: { id: contractId },
      });
      expect(deletedContract).toBeNull();
    });

    it("should return 404 when deleting non-existent contract", async () => {
      const fakeId = "00000000-0000-0000-0000-000000000000";
      const response = await request(app)
        .delete(`/api/contracts/${fakeId}`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(404);
    });
  });

  describe("POST /api/contracts/:id/analyze", () => {
    let contractId: string;

    beforeEach(async () => {
      const contract = await prisma.contract.create({
        data: {
          title: "Test Analyze Contract",
          sourceFileUrl: "/uploads/test.pdf",
          fileType: "application/pdf",
          fileSizeBytes: 50000,
          status: "pending",
          organizationId,
          uploadedByUserId: userId,
        },
      });
      contractId = contract.id;
    });

    it("should reject requests without authentication", async () => {
      const response = await request(app).post(
        `/api/contracts/${contractId}/analyze`,
      );
      expect(response.status).toBe(401);
    });

    it("should queue analysis job for contract", async () => {
      const response = await request(app)
        .post(`/api/contracts/${contractId}/analyze`)
        .set("Authorization", `Bearer ${authToken}`);

      expect([200, 201, 202]).toContain(response.status);
      expect(response.body).toHaveProperty("jobId");
      expect(response.body).toHaveProperty("message");
    });

    it("should return 404 for non-existent contract", async () => {
      const fakeId = "00000000-0000-0000-0000-000000000000";
      const response = await request(app)
        .post(`/api/contracts/${fakeId}/analyze`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(404);
    });
  });

  describe("GET /api/contracts/:id/jobs", () => {
    let contractId: string;

    beforeAll(async () => {
      const contract = await prisma.contract.create({
        data: {
          title: "Test Jobs Contract",
          sourceFileUrl: "/uploads/test.pdf",
          fileType: "application/pdf",
          fileSizeBytes: 50000,
          status: "pending",
          organizationId,
          uploadedByUserId: userId,
        },
      });
      contractId = contract.id;
    });

    it("should reject requests without authentication", async () => {
      const response = await request(app).get(
        `/api/contracts/${contractId}/jobs`,
      );
      expect(response.status).toBe(401);
    });

    it("should return jobs for contract", async () => {
      const response = await request(app)
        .get(`/api/contracts/${contractId}/jobs`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body).toHaveProperty("jobs");
      expect(Array.isArray(response.body.jobs)).toBe(true);
    });
  });
});
