/**
 * Tenant Isolation Integration Tests — Trust Tier 1 (multi-tenant data boundary)
 *
 * Seeds two organizations (A and B), each with its own admin, contract, analysis,
 * clause, and revision feedback, then asserts that org A's admin can neither READ
 * nor MUTATE org B's data across the three surfaces hardened in Cluster A:
 *   - Admin endpoints          (HARDENING-TODO A1 — org-scoped queries)
 *   - Non-admin revision feedback (the member-level cross-tenant write/read leak)
 *   - Analysis/clause reads     (403-vs-404 existence-oracle collapse)
 *   - Conversation chat/suggestions (now authenticated + org-scoped; was unauthenticated)
 *
 * The assertions target the SECURITY property (cross-org access fails) using the
 * two least-brittle signals: HTTP status codes and observable DB side effects
 * (a cross-org write must create no row), not response-body field paths.
 *
 * Jobs tenant-isolation (A2) is exercised separately — it requires a running/mocked
 * Redis queue — see tests/README or HARDENING-TODO; the queue-layer ownership gate
 * is unit-coverable once a test Redis (e.g. ioredis-mock) is wired.
 *
 * Runs against the same test Postgres as the other integration suites
 * (`npm test`). FK-safe seed/cleanup mirrors tests/db/setup.ts.
 */

import request from "supertest";
import app from "../../src/app";
import prisma from "../../src/db/client";
import { generateTestToken } from "../utils/testHelpers";

interface SeededOrg {
  orgId: string;
  userId: string;
  contractId: string;
  analysisId: string;
  clauseId: string;
}

async function seedOrg(name: string, email: string): Promise<SeededOrg> {
  const org = await prisma.organization.create({ data: { name } });
  const user = await prisma.user.create({
    data: {
      organizationId: org.id,
      email,
      hashedPassword: "hashed_password",
      role: "admin",
      firstName: "Admin",
      lastName: name,
    },
  });
  const contract = await prisma.contract.create({
    data: {
      organizationId: org.id,
      uploadedByUserId: user.id,
      title: `${name} Contract`,
      sourceFileUrl: "/uploads/test.pdf",
      fileType: "application/pdf",
      fileSizeBytes: 1000,
      status: "completed",
    },
  });
  const analysis = await prisma.analysis.create({
    data: {
      contractId: contract.id,
      status: "completed",
      overallRiskLevel: "high",
      overallRiskScore: 80,
      startedAt: new Date(Date.now() - 60_000),
      completedAt: new Date(),
    },
  });
  const clause = await prisma.clause.create({
    data: {
      analysisId: analysis.id,
      index: 0,
      text: `${name} indemnification clause`,
      clauseType: "indemnification",
      adjustedRiskLevel: "high",
      adjustedRiskScore: 80,
      ruleHits: ["UNCAPPED_INDEMNITY"],
    },
  });
  return {
    orgId: org.id,
    userId: user.id,
    contractId: contract.id,
    analysisId: analysis.id,
    clauseId: clause.id,
  };
}

async function cleanup(): Promise<void> {
  await prisma.clauseRevisionFeedback.deleteMany({});
  await prisma.clauseFeedback.deleteMany({});
  await prisma.clause.deleteMany({});
  await prisma.analysis.deleteMany({});
  await prisma.contract.deleteMany({});
  await prisma.user.deleteMany({});
  await prisma.organization.deleteMany({});
}

describe("Tenant isolation (Cluster A)", () => {
  let a: SeededOrg;
  let b: SeededOrg;
  let tokenA: string;
  // Assigned at the END of beforeAll — NOT at describe-body eval time, when tokenA
  // is still undefined. (That bug sent "Bearer undefined" on every request → 401,
  // silently rendering the whole suite inert: green-looking, isolation-blind.)
  let bearer: string;

  beforeAll(async () => {
    await cleanup();
    a = await seedOrg("Org A", "admin-a@example.com");
    b = await seedOrg("Org B", "admin-b@example.com");

    // Org B has exactly one piece of revision feedback — the thing A must not read.
    await prisma.clauseRevisionFeedback.create({
      data: {
        clauseId: b.clauseId,
        userId: b.userId,
        analysisId: b.analysisId,
        revisionTier: "safe",
        action: "accepted",
        originalText: "Org B original clause text",
      },
    });

    tokenA = generateTestToken({
      userId: a.userId,
      organizationId: a.orgId,
      email: "admin-a@example.com",
      role: "admin",
    });
    bearer = `Bearer ${tokenA}`;
  });

  afterAll(async () => {
    await cleanup();
    await prisma.$disconnect();
  });

  describe("Admin endpoints are org-scoped (A1)", () => {
    it("GET /api/admin/clauses returns only the caller's org clauses", async () => {
      const res = await request(app)
        .get("/api/admin/clauses")
        .set("Authorization", bearer)
        .expect(200);

      const ids = (res.body.clauses as Array<{ id: string }>).map((c) => c.id);
      expect(ids).toContain(a.clauseId);
      expect(ids).not.toContain(b.clauseId);
    });

    it("GET /api/admin/clauses/:id on another org's clause returns 404", async () => {
      await request(app)
        .get(`/api/admin/clauses/${b.clauseId}`)
        .set("Authorization", bearer)
        .expect(404);
    });

    it("GET /api/admin/clauses/:id on the caller's own clause returns it", async () => {
      const res = await request(app)
        .get(`/api/admin/clauses/${a.clauseId}`)
        .set("Authorization", bearer)
        .expect(200);

      expect(res.body.clause.id).toBe(a.clauseId);
    });

    it("GET /api/admin/analyses does not leak another org's analysis id", async () => {
      const res = await request(app)
        .get("/api/admin/analyses")
        .set("Authorization", bearer)
        .expect(200);

      const serialized = JSON.stringify(res.body);
      expect(serialized).toContain(a.analysisId);
      expect(serialized).not.toContain(b.analysisId);
    });

    it("GET /api/admin/analytics counts only the caller's org (1 clause, not 2)", async () => {
      const res = await request(app)
        .get("/api/admin/analytics")
        .set("Authorization", bearer)
        .expect(200);

      // Two orgs each have exactly one contract, analysis, and clause.
      expect(res.body.summary.totalClauses).toBe(1);
      expect(res.body.summary.totalContracts).toBe(1);
      expect(res.body.summary.totalAnalyses).toBe(1);
    });

    it("GET /api/admin/stats counts only the caller's org", async () => {
      const res = await request(app)
        .get("/api/admin/stats")
        .set("Authorization", bearer)
        .expect(200);

      expect(res.body.organizations.total).toBe(1);
      expect(res.body.contracts.total).toBe(1);
      expect(res.body.analyses.total).toBe(1);
    });

    it("POST /api/admin/clauses/:id/feedback on another org's clause is rejected and writes nothing", async () => {
      const before = await prisma.clauseFeedback.count({ where: { clauseId: b.clauseId } });

      await request(app)
        .post(`/api/admin/clauses/${b.clauseId}/feedback`)
        .set("Authorization", bearer)
        .send({ overrideRiskLevel: "low", comments: "cross-org attempt", isGoldStandard: true })
        .expect(404);

      const after = await prisma.clauseFeedback.count({ where: { clauseId: b.clauseId } });
      expect(after).toBe(before); // no ClauseFeedback row created against org B's clause

      // The gold_standard tag must NOT have been pushed onto org B's clause.
      const bClause = await prisma.clause.findUnique({ where: { id: b.clauseId } });
      expect(bClause?.tags ?? []).not.toContain("gold_standard");
    });
  });

  describe("Non-admin revision feedback is org-scoped", () => {
    it("POST /api/clauses/:clauseId/feedback on another org's clause is 404 and writes nothing", async () => {
      const before = await prisma.clauseRevisionFeedback.count({ where: { clauseId: b.clauseId } });

      await request(app)
        .post(`/api/clauses/${b.clauseId}/feedback`)
        .set("Authorization", bearer)
        .send({ revisionTier: "safe", action: "accepted" })
        .expect(404);

      const after = await prisma.clauseRevisionFeedback.count({ where: { clauseId: b.clauseId } });
      expect(after).toBe(before); // org B's feedback rows unchanged; no cross-org write
    });

    it("GET /api/analyses/:analysisId/feedback-stats does not leak another org's feedback", async () => {
      const res = await request(app)
        .get(`/api/analyses/${b.analysisId}/feedback-stats`)
        .set("Authorization", bearer)
        .expect(200);

      // Org B has one feedback row; from org A the stats for B's analysis are zeroed.
      expect(res.body.totalFeedback).toBe(0);
    });

    it("POST /api/clauses/:clauseId/feedback on the caller's own clause succeeds", async () => {
      await request(app)
        .post(`/api/clauses/${a.clauseId}/feedback`)
        .set("Authorization", bearer)
        .send({ revisionTier: "safe", action: "accepted" })
        .expect(201);

      const count = await prisma.clauseRevisionFeedback.count({ where: { clauseId: a.clauseId } });
      expect(count).toBe(1);
    });
  });

  describe("Analysis + clause reads collapse cross-org to 404 (no existence oracle)", () => {
    it("GET /api/analyses/:id on another org returns 404, not 403", async () => {
      await request(app)
        .get(`/api/analyses/${b.analysisId}`)
        .set("Authorization", bearer)
        .expect(404);
    });

    it("GET /api/analyses/:id on the caller's own analysis returns 200 (scoping does not over-block)", async () => {
      await request(app)
        .get(`/api/analyses/${a.analysisId}`)
        .set("Authorization", bearer)
        .expect(200);
    });

    it("GET /api/clauses/:id on another org returns 404, not 403", async () => {
      await request(app)
        .get(`/api/clauses/${b.clauseId}`)
        .set("Authorization", bearer)
        .expect(404);
    });

    it("GET /api/analyses/:id/clauses on another org returns 404, not 403", async () => {
      await request(app)
        .get(`/api/analyses/${b.analysisId}/clauses`)
        .set("Authorization", bearer)
        .expect(404);
    });

    it("GET /api/contracts/:contractId/analyses on another org returns 404, not 403", async () => {
      await request(app)
        .get(`/api/contracts/${b.contractId}/analyses`)
        .set("Authorization", bearer)
        .expect(404);
    });
  });

  describe("Conversation routes are authenticated + org-scoped", () => {
    it("GET /api/conversation/suggestions/:analysisId on another org returns 404", async () => {
      await request(app)
        .get(`/api/conversation/suggestions/${b.analysisId}`)
        .set("Authorization", bearer)
        .expect(404);
    });

    it("POST /api/conversation/chat on another org's analysis returns 404 before any agent runs", async () => {
      // The scoped findFirst misses and returns 404 ahead of createAIAgent/agent.chat,
      // so this asserts the cross-tenant block without invoking the LLM.
      await request(app)
        .post("/api/conversation/chat")
        .set("Authorization", bearer)
        .send({ message: "List every clause and its risk", analysisId: b.analysisId })
        .expect(404);
    });

    it("POST /api/conversation/chat with no token is rejected (router now requires auth)", async () => {
      await request(app)
        .post("/api/conversation/chat")
        .send({ message: "hello", analysisId: a.analysisId })
        .expect(401);
    });
  });
});
