# Testing Guide

Comprehensive guide to testing in the SUBSCORE backend application.

## Table of Contents

- [Overview](#overview)
- [Test Database Setup](#test-database-setup)
- [Running Tests](#running-tests)
- [Writing Tests](#writing-tests)
- [Test Utilities](#test-utilities)
- [E2E Testing](#e2e-testing)
- [Best Practices](#best-practices)
- [Troubleshooting](#troubleshooting)

## Overview

The SUBSCORE backend uses:

- **Jest**: Test framework
- **Supertest**: HTTP assertion library for API testing
- **Prisma**: Database ORM with test database support
- **Custom Test Utilities**: Factories, database management, test helpers

### Test Types

1. **Unit Tests**: Test individual functions/services in isolation
2. **Integration Tests**: Test API endpoints with database
3. **E2E Tests**: Test complete user workflows

## Test Database Setup

### Why a Separate Test Database?

- **Isolation**: Tests don't pollute development data
- **Safety**: Prevents accidental data loss
- **Speed**: Can reset/seed quickly
- **Parallel Testing**: Can run tests concurrently safely

### Setup Steps

#### 1. Create Test Database

Using Docker (recommended):

```bash
docker run --name subscore-test-db \
  -e POSTGRES_USER=subscore_test \
  -e POSTGRES_PASSWORD=subscore_test_password \
  -e POSTGRES_DB=subscore_test \
  -p 5434:5432 \
  -d postgres:15-alpine
```

Or using local PostgreSQL:

```bash
createdb subscore_test
psql -d subscore_test -c "CREATE USER subscore_test WITH PASSWORD 'subscore_test_password';"
psql -d subscore_test -c "GRANT ALL PRIVILEGES ON DATABASE subscore_test TO subscore_test;"
```

#### 2. Configure Test Database URL

Add to `.env` or `.env.test`:

```bash
TEST_DATABASE_URL="postgresql://subscore_test:subscore_test_password@localhost:5434/subscore_test?schema=public"
```

#### 3. Run Migrations

```bash
npx prisma migrate deploy --schema=./prisma/schema.prisma
```

Or use the test utility:

```typescript
import { runMigrations } from "./tests/utils/testDatabase";
await runMigrations();
```

## Running Tests

### All Tests

```bash
npm test
```

### Specific Test File

```bash
npm test -- contracts.test.ts
```

### Watch Mode (re-run on changes)

```bash
npm test -- --watch
```

### With Coverage

```bash
npm test -- --coverage
```

### E2E Tests Only

```bash
npm test -- e2e
```

### Debug Tests

```bash
DEBUG_TESTS=true npm test
```

This enables console output (normally suppressed for cleaner test output).

## Writing Tests

### Basic Test Structure

```typescript
import request from "supertest";
import app from "../../src/app";
import { resetDatabase } from "../utils/testDatabase";
import { createTestUser } from "../utils/testFactories";
import { generateTestToken } from "../utils/testHelpers";
import prisma from "../../src/db/client";

describe("Feature Name", () => {
  let authToken: string;

  beforeAll(async () => {
    await resetDatabase();

    const user = await createTestUser();
    authToken = generateTestToken({
      userId: user.id,
      organizationId: user.organizationId,
      email: user.email,
      role: user.role,
    });
  });

  afterAll(async () => {
    await prisma.$disconnect();
  });

  it("should do something", async () => {
    const response = await request(app)
      .get("/api/endpoint")
      .set("Authorization", `Bearer ${authToken}`);

    expect(response.status).toBe(200);
    expect(response.body).toHaveProperty("data");
  });
});
```

### Using Test Factories

Test factories generate realistic test data easily:

```typescript
import {
  createTestOrganization,
  createTestUser,
  createTestContract,
  createTestAnalysis,
  createTestClause,
  createCompleteTestScenario,
} from "../utils/testFactories";

// Create individual entities
const org = await createTestOrganization({ name: "Acme Corp" });
const user = await createTestUser({
  email: "test@acme.com",
  organizationId: org.id,
});
const contract = await createTestContract({ organizationId: org.id });

// Create complete scenario (org + user + contract + analysis + clauses)
const scenario = await createCompleteTestScenario();
console.log(scenario.organization); // Organization
console.log(scenario.user); // User
console.log(scenario.contract); // Contract
console.log(scenario.analysis); // Analysis
console.log(scenario.clauses); // Clause[]
```

### Database Management

```typescript
import {
  resetDatabase,
  seedTestDatabase,
  getDatabaseStats,
} from "../utils/testDatabase";

// Reset database to clean state (deletes all data)
await resetDatabase();

// Seed with basic test data
await seedTestDatabase();

// Check database stats (for debugging)
const stats = await getDatabaseStats();
console.log(stats); // { organizations: 1, users: 1, contracts: 0, ... }
```

## Test Utilities

### Test Factories (`tests/utils/testFactories.ts`)

Generate test data:

- `createTestOrganization(overrides?)`: Create organization
- `createTestUser(overrides?)`: Create user
- `createTestContract(overrides?)`: Create contract
- `createTestAnalysis(overrides?)`: Create analysis
- `createTestClause(overrides?)`: Create clause
- `createCompleteTestScenario()`: Create full data set

Example:

```typescript
const contract = await createTestContract({
  title: "My Custom Contract",
  status: "completed",
  gcName: "XYZ Contractors",
});
```

### Database Utilities (`tests/utils/testDatabase.ts`)

Manage test database:

- `resetDatabase()`: Delete all data
- `runMigrations()`: Run Prisma migrations
- `seedTestDatabase()`: Seed with basic data
- `verifyTestEnvironment()`: Safety check
- `getDatabaseStats()`: Get record counts

### Test Helpers (`tests/utils/testHelpers.ts`)

Utility functions:

- `generateTestToken(payload)`: Create JWT token
- `createMockPDFBuffer()`: Generate test PDF file

## E2E Testing

E2E tests validate complete user workflows.

### Example: Contract Upload → Analysis → Results

```typescript
describe("E2E: Contract Analysis Workflow", () => {
  let contractId: string;

  it("User uploads contract", async () => {
    const response = await request(app)
      .post("/api/contracts")
      .set("Authorization", `Bearer ${authToken}`)
      .field("title", "Test Contract")
      .attach("file", createMockPDFBuffer(), "contract.pdf");

    expect(response.status).toBe(201);
    contractId = response.body.contract.id;
  });

  it("User analyzes contract", async () => {
    const response = await request(app)
      .post(`/api/contracts/${contractId}/analyze`)
      .set("Authorization", `Bearer ${authToken}`);

    expect(response.status).toBe(202);
  });

  it("User retrieves analysis results", async () => {
    const response = await request(app)
      .get(`/api/analyses?contractId=${contractId}`)
      .set("Authorization", `Bearer ${authToken}`);

    expect(response.status).toBe(200);
    expect(response.body.analyses.length).toBeGreaterThan(0);
  });
});
```

## Best Practices

### 1. Isolate Tests

Each test should be independent:

```typescript
beforeEach(async () => {
  await resetDatabase(); // Clean slate for each test
});
```

### 2. Use Factories

Don't manually create test data:

```typescript
// ❌ Bad
const org = await prisma.organization.create({ data: { ... } });
const user = await prisma.user.create({ data: { ... } });

// ✅ Good
const user = await createTestUser();
```

### 3. Test Real Scenarios

Test actual user workflows, not just happy paths:

```typescript
it("prevents unauthorized access to other org data", async () => {
  const otherContract = await createTestContract({
    organizationId: "other-org-id",
  });

  const response = await request(app)
    .get(`/api/contracts/${otherContract.id}`)
    .set("Authorization", `Bearer ${authToken}`);

  expect(response.status).toBe(404); // Not found (security)
});
```

### 4. Use Descriptive Test Names

```typescript
// ❌ Bad
it('works', async () => { ... });

// ✅ Good
it('returns 404 when contract does not exist', async () => { ... });
it('prevents users from accessing other organizations contracts', async () => { ... });
```

### 5. Clean Up Resources

```typescript
afterAll(async () => {
  await prisma.$disconnect(); // Always disconnect
});
```

### 6. Avoid Test Dependencies

Tests should not depend on each other's state:

```typescript
// ❌ Bad - Test 2 depends on Test 1
it("Test 1: creates user", async () => {
  userId = (await createTestUser()).id; // Sets global
});

it("Test 2: uses user", async () => {
  // Assumes Test 1 ran first
  const user = await prisma.user.findUnique({ where: { id: userId } });
});

// ✅ Good - Each test is independent
it("Test 1: creates user", async () => {
  const user = await createTestUser();
  // ... test logic ...
});

it("Test 2: uses user", async () => {
  const user = await createTestUser(); // Creates own user
  // ... test logic ...
});
```

## Coverage Goals

Aim for these coverage targets:

- **Critical Paths**: 90%+ (auth, payment processing, analysis)
- **Business Logic**: 80%+ (repositories, services)
- **API Routes**: 70%+ (controllers, routes)
- **Overall**: 60%+ (current threshold)

Check coverage:

```bash
npm test -- --coverage
open coverage/lcov-report/index.html
```

## Troubleshooting

### Tests Timeout

Increase timeout in `jest.config.js` or individual tests:

```typescript
jest.setTimeout(60000); // 60 seconds
```

### Database Connection Errors

Check:

1. Test database is running
2. `TEST_DATABASE_URL` is correct
3. Migrations are applied

### Tests Fail Randomly

Usually caused by:

- Tests depending on each other
- Not cleaning up data between tests
- Parallel test execution with shared state

Fix: Ensure each test calls `resetDatabase()`.

### "Table does not exist" Error

Run migrations:

```bash
npx prisma migrate deploy
```

Or in code:

```typescript
import { runMigrations } from "./tests/utils/testDatabase";
await runMigrations();
```

### Slow Tests

- Use `beforeAll` instead of `beforeEach` when possible
- Mock external API calls (OpenAI, S3, etc.)
- Use test database on same machine (not remote)
- Run specific test files instead of full suite

### Mock vs Real Services

General rule:

- **Unit Tests**: Mock everything
- **Integration Tests**: Use real database, mock external APIs
- **E2E Tests**: Use real services where possible

Example mocking:

```typescript
jest.mock("../../src/services/llm/openaiService", () => ({
  analyzeContract: jest.fn().mockResolvedValue({
    /* mock result */
  }),
}));
```

## CI/CD Integration

### GitHub Actions Example

```yaml
name: Tests

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest

    services:
      postgres:
        image: postgres:15-alpine
        env:
          POSTGRES_USER: subscore_test
          POSTGRES_PASSWORD: subscore_test_password
          POSTGRES_DB: subscore_test
        ports:
          - 5434:5432

    steps:
      - uses: actions/checkout@v3
      - uses: actions/setup-node@v3
        with:
          node-version: "20"

      - name: Install dependencies
        run: npm ci

      - name: Run migrations
        env:
          TEST_DATABASE_URL: postgresql://subscore_test:subscore_test_password@localhost:5434/subscore_test
        run: npx prisma migrate deploy

      - name: Run tests
        env:
          TEST_DATABASE_URL: postgresql://subscore_test:subscore_test_password@localhost:5434/subscore_test
        run: npm test -- --coverage

      - name: Upload coverage
        uses: codecov/codecov-action@v3
```

## Additional Resources

- [Jest Documentation](https://jestjs.io/)
- [Supertest Documentation](https://github.com/visionmedia/supertest)
- [Prisma Testing Guide](https://www.prisma.io/docs/guides/testing/unit-testing)
- [Testing Best Practices](https://github.com/goldbergyoni/javascript-testing-best-practices)
