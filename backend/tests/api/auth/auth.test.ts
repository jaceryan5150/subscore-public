/**
 * Auth Integration Tests
 * Tests for signup, login, logout, and me endpoints
 */

import request from "supertest";
import app from "../../../src/app";
import { setupTestDatabase, teardownTestDatabase } from "../../db/setup";

describe("Auth API", () => {
  beforeAll(async () => {
    await setupTestDatabase();
  });

  afterAll(async () => {
    await teardownTestDatabase();
  });

  describe("POST /api/auth/signup", () => {
    it("should create a new user and organization", async () => {
      const signupData = {
        email: "test@example.com",
        password: "Test1234",
        organizationName: "Test Construction Co",
        firstName: "Test",
        lastName: "User",
      };

      const response = await request(app)
        .post("/api/auth/signup")
        .send(signupData)
        .expect(201);

      expect(response.body.user).toBeDefined();
      expect(response.body.organization).toBeDefined();
      expect(response.body.accessToken).toBeDefined();
      expect(response.body.user.email).toBe(signupData.email);
      expect(response.body.user.role).toBe("admin");
      expect(response.body.organization.name).toBe(signupData.organizationName);
    });

    it("should reject signup with existing email", async () => {
      const signupData = {
        email: "duplicate@example.com",
        password: "Test1234",
        organizationName: "Company A",
      };

      // First signup
      await request(app).post("/api/auth/signup").send(signupData).expect(201);

      // Duplicate signup
      const response = await request(app)
        .post("/api/auth/signup")
        .send(signupData)
        .expect(409);

      expect(response.body.error).toContain("already registered");
    });

    it("should reject weak passwords", async () => {
      const signupData = {
        email: "weak@example.com",
        password: "weak",
        organizationName: "Test Org",
      };

      const response = await request(app)
        .post("/api/auth/signup")
        .send(signupData)
        .expect(400);

      expect(response.body.error).toContain("Password");
    });

    it("should reject invalid email format", async () => {
      const signupData = {
        email: "not-an-email",
        password: "Test1234",
        organizationName: "Test Org",
      };

      const response = await request(app)
        .post("/api/auth/signup")
        .send(signupData)
        .expect(400);

      expect(response.body.error).toContain("email");
    });

    it("should reject missing required fields", async () => {
      const response = await request(app)
        .post("/api/auth/signup")
        .send({
          email: "test@example.com",
          // Missing password and organizationName
        })
        .expect(400);

      expect(response.body.error).toContain("required");
    });
  });

  describe("POST /api/auth/login", () => {
    const testUser = {
      email: "login-test@example.com",
      password: "Test1234",
      organizationName: "Login Test Co",
    };

    beforeEach(async () => {
      // Create test user
      await request(app).post("/api/auth/signup").send(testUser);
    });

    it("should login with valid credentials", async () => {
      const response = await request(app)
        .post("/api/auth/login")
        .send({
          email: testUser.email,
          password: testUser.password,
        })
        .expect(200);

      expect(response.body.user).toBeDefined();
      expect(response.body.organization).toBeDefined();
      expect(response.body.accessToken).toBeDefined();
      expect(response.body.user.email).toBe(testUser.email);
    });

    it("should reject invalid email", async () => {
      const response = await request(app)
        .post("/api/auth/login")
        .send({
          email: "nonexistent@example.com",
          password: "Test1234",
        })
        .expect(401);

      expect(response.body.error).toContain("Invalid credentials");
    });

    it("should reject invalid password", async () => {
      const response = await request(app)
        .post("/api/auth/login")
        .send({
          email: testUser.email,
          password: "WrongPassword123",
        })
        .expect(401);

      expect(response.body.error).toContain("Invalid credentials");
    });

    it("should reject missing fields", async () => {
      const response = await request(app)
        .post("/api/auth/login")
        .send({
          email: testUser.email,
          // Missing password
        })
        .expect(400);

      expect(response.body.error).toContain("required");
    });
  });

  describe("GET /api/auth/me", () => {
    let accessToken: string;

    beforeEach(async () => {
      // Create and login test user
      const signupResponse = await request(app)
        .post("/api/auth/signup")
        .send({
          email: "me-test@example.com",
          password: "Test1234",
          organizationName: "Me Test Co",
        });

      accessToken = signupResponse.body.accessToken;
    });

    it("should return current user with valid token", async () => {
      const response = await request(app)
        .get("/api/auth/me")
        .set("Authorization", `Bearer ${accessToken}`)
        .expect(200);

      expect(response.body.user).toBeDefined();
      expect(response.body.organization).toBeDefined();
      expect(response.body.user.email).toBe("me-test@example.com");
    });

    it("should reject request without token", async () => {
      const response = await request(app)
        .get("/api/auth/me")
        .expect(401);

      expect(response.body.error).toContain("Authentication required");
    });

    it("should reject request with invalid token", async () => {
      const response = await request(app)
        .get("/api/auth/me")
        .set("Authorization", "Bearer invalid-token")
        .expect(401);

      expect(response.body.error).toContain("Authentication failed");
    });
  });

  describe("POST /api/auth/logout", () => {
    it("should logout successfully", async () => {
      const response = await request(app)
        .post("/api/auth/logout")
        .expect(200);

      expect(response.body.message).toContain("Logged out");
    });
  });
});
