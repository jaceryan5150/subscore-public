/**
 * E2E Test: Complete Contract Analysis Workflow
 * Tests the full user journey from upload to analysis results
 */

import request from "supertest";
import app from "../../src/app";
import { resetDatabase } from "../utils/testDatabase";
import { createTestOrganization, createTestUser } from "../utils/testFactories";
import { generateTestToken, createMockPDFBuffer } from "../utils/testHelpers";
import prisma from "../../src/db/client";

describe("E2E: Contract Analysis Workflow", () => {
  let authToken: string;
  let userId: string;
  let organizationId: string;

  beforeAll(async () => {
    // Reset database to clean state
    await resetDatabase();

    // Create test organization and user
    const organization = await createTestOrganization({
      name: "E2E Test Organization",
    });
    organizationId = organization.id;

    const user = await createTestUser({
      email: "e2e@test.com",
      organizationId,
      role: "admin",
    });
    userId = user.id;

    // Generate authentication token
    authToken = generateTestToken({
      userId,
      organizationId,
      email: user.email,
      role: user.role,
    });
  });

  afterAll(async () => {
    await prisma.$disconnect();
  });

  describe("Complete User Journey", () => {
    let contractId: string;
    let analysisJobId: string;

    it("Step 1: User uploads a contract", async () => {
      const response = await request(app)
        .post("/api/contracts")
        .set("Authorization", `Bearer ${authToken}`)
        .field("title", "E2E Test Construction Contract")
        .field("gcName", "ABC Construction LLC")
        .field("projectName", "Downtown Office Building")
        .attach("file", createMockPDFBuffer(), "contract.pdf");

      expect(response.status).toBe(201);
      expect(response.body).toHaveProperty("contract");
      expect(response.body.contract).toMatchObject({
        title: "E2E Test Construction Contract",
        gcName: "ABC Construction LLC",
        projectName: "Downtown Office Building",
        status: "pending",
        organizationId,
      });

      contractId = response.body.contract.id;
    });

    it("Step 2: User initiates contract analysis", async () => {
      const response = await request(app)
        .post(`/api/contracts/${contractId}/analyze`)
        .set("Authorization", `Bearer ${authToken}`);

      expect([200, 201, 202]).toContain(response.status);
      expect(response.body).toHaveProperty("jobId");
      expect(response.body).toHaveProperty("message");

      analysisJobId = response.body.jobId;
    });

    it("Step 3: User checks job status", async () => {
      const response = await request(app)
        .get(`/api/jobs/${analysisJobId}`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body).toHaveProperty("job");
      expect(["waiting", "active", "completed", "failed"]).toContain(
        response.body.job.state,
      );
    });

    it("Step 4: User retrieves contract details", async () => {
      const response = await request(app)
        .get(`/api/contracts/${contractId}`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body).toHaveProperty("contract");
      expect(response.body.contract.id).toBe(contractId);
    });

    it("Step 5: User lists all their contracts", async () => {
      const response = await request(app)
        .get("/api/contracts")
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      expect(response.body).toHaveProperty("contracts");
      expect(Array.isArray(response.body.contracts)).toBe(true);
      expect(response.body.contracts.length).toBeGreaterThan(0);

      // Verify our contract is in the list
      const ourContract = response.body.contracts.find(
        (c: { id: string }) => c.id === contractId,
      );
      expect(ourContract).toBeDefined();
    });

    it("Step 6: User deletes the contract", async () => {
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
  });

  describe("Error Handling", () => {
    it("Rejects unauthenticated requests", async () => {
      const response = await request(app).get("/api/contracts");

      expect(response.status).toBe(401);
      expect(response.body).toHaveProperty("error");
    });

    it("Rejects invalid file types", async () => {
      const response = await request(app)
        .post("/api/contracts")
        .set("Authorization", `Bearer ${authToken}`)
        .field("title", "Invalid File Test")
        .attach("file", Buffer.from("not a pdf"), "file.txt");

      expect(response.status).toBe(400);
    });

    it("Returns 404 for non-existent contract", async () => {
      const fakeId = "00000000-0000-0000-0000-000000000000";
      const response = await request(app)
        .get(`/api/contracts/${fakeId}`)
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(404);
    });

    it("Prevents access to other organization's contracts", async () => {
      // Create another organization and contract
      const otherOrg = await createTestOrganization({
        name: "Other Organization",
      });
      const otherUser = await createTestUser({
        email: "other@test.com",
        organizationId: otherOrg.id,
      });

      // Create contract for other org
      const otherContract = await prisma.contract.create({
        data: {
          title: "Other Org Contract",
          sourceFileUrl: "/uploads/other.pdf",
          fileType: "application/pdf",
          fileSizeBytes: 1000,
          status: "pending",
          organizationId: otherOrg.id,
          uploadedByUserId: otherUser.id,
        },
      });

      // Try to access with our token (different org)
      const response = await request(app)
        .get(`/api/contracts/${otherContract.id}`)
        .set("Authorization", `Bearer ${authToken}`);

      // Should return 404 (not revealing that it exists)
      expect(response.status).toBe(404);
    });
  });

  describe("Data Validation", () => {
    it("Validates required fields on upload", async () => {
      const response = await request(app)
        .post("/api/contracts")
        .set("Authorization", `Bearer ${authToken}`)
        .attach("file", createMockPDFBuffer(), "contract.pdf");
      // Missing title, gcName, projectName

      expect([400, 422]).toContain(response.status);
    });

    it("Validates pagination parameters", async () => {
      const response = await request(app)
        .get("/api/contracts?page=-1&pageSize=1000")
        .set("Authorization", `Bearer ${authToken}`);

      expect(response.status).toBe(200);
      // Should use default/max values instead of invalid ones
      expect(response.body.page).toBeGreaterThanOrEqual(1);
      expect(response.body.pageSize).toBeLessThanOrEqual(100);
    });
  });
});
