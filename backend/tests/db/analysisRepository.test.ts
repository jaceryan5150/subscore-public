/**
 * Analysis Repository Tests
 * Integration tests for analysis and clause operations
 */

import { analysisRepository, contractRepository } from "../../src/db/repositories";
import {
  setupTestDatabase,
  teardownTestDatabase,
  createTestOrganization,
  createTestUser,
} from "./setup";

describe("AnalysisRepository", () => {
  let organizationId: string;
  let userId: string;
  let contractId: string;

  beforeAll(async () => {
    await setupTestDatabase();
  });

  afterAll(async () => {
    await teardownTestDatabase();
  });

  beforeEach(async () => {
    const org = await createTestOrganization();
    organizationId = org.id;

    const user = await createTestUser(organizationId);
    userId = user.id;

    const contract = await contractRepository.create({
      organizationId,
      uploadedByUserId: userId,
      title: "Test Contract",
      sourceFileUrl: "/storage/test.pdf",
      fileType: "application/pdf",
      fileSizeBytes: 1024000,
    });
    contractId = contract.id;
  });

  describe("create", () => {
    it("should create a new analysis", async () => {
      const analysis = await analysisRepository.create({
        contractId,
        llmModel: "gpt-4-turbo",
        promptVersion: "1.0.0",
        rulesetVersion: "1.0.0",
      });

      expect(analysis).toBeDefined();
      expect(analysis.id).toBeDefined();
      expect(analysis.contractId).toBe(contractId);
      expect(analysis.status).toBe("not_started");
      expect(analysis.llmModel).toBe("gpt-4-turbo");
    });
  });

  describe("findLatestForContract", () => {
    it("should find the most recent analysis", async () => {
      // Create two analyses
      await analysisRepository.create({ contractId });
      const second = await analysisRepository.create({ contractId });

      const latest = await analysisRepository.findLatestForContract(contractId);

      expect(latest?.id).toBe(second.id);
    });
  });

  describe("updateStatus", () => {
    it("should update status and set startedAt", async () => {
      const analysis = await analysisRepository.create({ contractId });

      const updated = await analysisRepository.updateStatus(
        analysis.id,
        "in_progress"
      );

      expect(updated.status).toBe("in_progress");
      expect(updated.startedAt).toBeDefined();
    });

    it("should update status and set completedAt", async () => {
      const analysis = await analysisRepository.create({ contractId });

      const updated = await analysisRepository.updateStatus(
        analysis.id,
        "completed"
      );

      expect(updated.status).toBe("completed");
      expect(updated.completedAt).toBeDefined();
    });
  });

  describe("clause operations", () => {
    let analysisId: string;

    beforeEach(async () => {
      const analysis = await analysisRepository.create({ contractId });
      analysisId = analysis.id;
    });

    it("should create a clause", async () => {
      const clause = await analysisRepository.createClause({
        analysisId,
        index: 0,
        heading: "Indemnity",
        text: "Subcontractor shall indemnify...",
        pageStart: 1,
        pageEnd: 1,
      });

      expect(clause).toBeDefined();
      expect(clause.analysisId).toBe(analysisId);
      expect(clause.heading).toBe("Indemnity");
      expect(clause.text).toBe("Subcontractor shall indemnify...");
    });

    it("should bulk create clauses", async () => {
      const clauses = [
        {
          analysisId,
          index: 0,
          text: "Clause 1",
        },
        {
          analysisId,
          index: 1,
          text: "Clause 2",
        },
        {
          analysisId,
          index: 2,
          text: "Clause 3",
        },
      ];

      const count = await analysisRepository.createManyClause(clauses);
      expect(count).toBe(3);

      const result = await analysisRepository.listClauses(analysisId);
      expect(result.total).toBe(3);
    });

    it("should list clauses in order", async () => {
      await analysisRepository.createManyClause([
        { analysisId, index: 2, text: "Third" },
        { analysisId, index: 0, text: "First" },
        { analysisId, index: 1, text: "Second" },
      ]);

      const result = await analysisRepository.listClauses(analysisId);

      expect(result.clauses[0].text).toBe("First");
      expect(result.clauses[1].text).toBe("Second");
      expect(result.clauses[2].text).toBe("Third");
    });

    it("should update clause with risk assessment", async () => {
      const clause = await analysisRepository.createClause({
        analysisId,
        index: 0,
        text: "Indemnity clause",
      });

      const updated = await analysisRepository.updateClause(clause.id, {
        clauseType: "indemnity",
        subType: "broad_indemnity",
        llmRiskLevel: "high",
        llmRiskScore: 85,
        llmExplanation: "Broad indemnity shifts significant risk",
        ruleHits: ["broad-indemnity"],
        tags: ["shifted-risk"],
        adjustedRiskLevel: "high",
        adjustedRiskScore: 90,
      });

      expect(updated.clauseType).toBe("indemnity");
      expect(updated.llmRiskLevel).toBe("high");
      expect(updated.adjustedRiskScore).toBe(90);
      expect(updated.tags).toContain("shifted-risk");
    });
  });
});
