module.exports = {
  preset: "ts-jest",
  testEnvironment: "node",
  moduleNameMapper: {
    "^@common/(.*)$": "<rootDir>/../common/types/$1"
  },
  // Coverage configuration
  collectCoverageFrom: [
    "src/**/*.ts",
    "!src/**/*.d.ts",
    "!src/server.ts", // Entry point
    "!src/worker.ts", // Worker entry point
  ],
  coverageDirectory: "coverage",
  coverageReporters: ["text", "lcov", "html"],
  coverageThreshold: {
    global: {
      branches: 60,
      functions: 60,
      lines: 60,
      statements: 60,
    },
  },
  // Test patterns
  testMatch: ["**/tests/**/*.test.ts"],
  // Setup files
  setupFilesAfterEnv: ["<rootDir>/tests/setup.ts"],
  // Timeout for async tests
  testTimeout: 10000,
};
