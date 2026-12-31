/**
 * Generate Test JWT Token
 * Creates a valid JWT token for testing API endpoints
 */

import jwt from "jsonwebtoken";

const JWT_SECRET = process.env.JWT_SECRET || "change-this-secret-in-production";

const payload = {
  userId: "test-user-123",
  organizationId: "test-org-456",
  email: "test@example.com",
  role: "admin",
};

const token = jwt.sign(payload, JWT_SECRET, {
  expiresIn: "1d",
});

console.log("\n=== TEST JWT TOKEN ===");
console.log(token);
console.log("\n=== USAGE ===");
console.log(`Authorization: Bearer ${token}`);
console.log("\n");
