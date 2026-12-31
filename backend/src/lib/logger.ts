/**
 * Structured Logger
 * Winston-based logging with structured fields and file rotation
 */

import winston from "winston";
import path from "path";
import fs from "fs";

const LOG_DIR = path.join(__dirname, "../../logs");

// Ensure logs directory exists
if (!fs.existsSync(LOG_DIR)) {
  fs.mkdirSync(LOG_DIR, { recursive: true });
}

// Custom format with structured fields
const logFormat = winston.format.combine(
  winston.format.timestamp({ format: "YYYY-MM-DD HH:mm:ss" }),
  winston.format.errors({ stack: true }),
  winston.format.metadata({ fillExcept: ["message", "level", "timestamp"] }),
  winston.format.json()
);

// Console format for development (more readable)
const consoleFormat = winston.format.combine(
  winston.format.timestamp({ format: "HH:mm:ss" }),
  winston.format.colorize(),
  winston.format.printf((info) => {
    const { timestamp, level, message, metadata } = info as any;

    // Build structured context string
    const context: string[] = [];
    if (metadata?.correlationId) context.push(`cid=${metadata.correlationId.slice(0, 8)}`);
    if (metadata?.userId) context.push(`uid=${metadata.userId.slice(0, 8)}`);
    if (metadata?.orgId) context.push(`org=${metadata.orgId.slice(0, 8)}`);
    if (metadata?.contractId) context.push(`contract=${metadata.contractId.slice(0, 8)}`);
    if (metadata?.analysisId) context.push(`analysis=${metadata.analysisId.slice(0, 8)}`);

    const contextStr = context.length > 0 ? ` [${context.join(", ")}]` : "";

    return `${timestamp} ${level}: ${message}${contextStr}`;
  })
);

// Create winston logger
const logger = winston.createLogger({
  level: process.env.LOG_LEVEL || "info",
  format: logFormat,
  transports: [
    // Error log file
    new winston.transports.File({
      filename: path.join(LOG_DIR, "error.log"),
      level: "error",
      maxsize: 10 * 1024 * 1024, // 10MB
      maxFiles: 14, // Keep 14 days
    }),
    // Combined log file
    new winston.transports.File({
      filename: path.join(LOG_DIR, "app.log"),
      maxsize: 10 * 1024 * 1024, // 10MB
      maxFiles: 14, // Keep 14 days
    }),
  ],
});

// Add console logging in non-production
if (process.env.NODE_ENV !== "production") {
  logger.add(
    new winston.transports.Console({
      format: consoleFormat,
    })
  );
}

/**
 * Structured logging interface
 */
export interface LogContext {
  correlationId?: string;
  userId?: string;
  orgId?: string;
  organizationId?: string;
  contractId?: string;
  analysisId?: string;
  clauseId?: string;
  [key: string]: any;
}

/**
 * Get correlation ID from request context if available
 * Lazily imported to avoid circular dependency
 */
function getCorrelationIdFromContext(): string | undefined {
  try {
    // Dynamic import to avoid circular dependency
    const { getCorrelationId } = require("../middleware/correlationId");
    const id = getCorrelationId();
    return id !== "unknown" ? id : undefined;
  } catch {
    return undefined;
  }
}

/**
 * Log with structured context
 */
export function logInfo(message: string, context?: LogContext) {
  logger.info(message, { ...normalizeContext(context) });
}

export function logError(message: string, error?: Error | unknown, context?: LogContext) {
  const errorInfo: any = {};

  if (error instanceof Error) {
    errorInfo.error = error.message;
    errorInfo.stack = error.stack;
  } else if (error) {
    errorInfo.error = String(error);
  }

  logger.error(message, {
    ...normalizeContext(context),
    ...errorInfo,
  });
}

export function logWarn(message: string, context?: LogContext) {
  logger.warn(message, { ...normalizeContext(context) });
}

export function logDebug(message: string, context?: LogContext) {
  logger.debug(message, { ...normalizeContext(context) });
}

/**
 * Normalize context fields
 */
function normalizeContext(context?: LogContext): Record<string, any> {
  const normalized: Record<string, any> = {};

  // Auto-add correlation ID from request context if not provided
  const correlationId = context?.correlationId || getCorrelationIdFromContext();
  if (correlationId) {
    normalized.correlationId = correlationId;
  }

  if (!context) return normalized;

  // Normalize organizationId to orgId
  if (context.organizationId) {
    normalized.orgId = context.organizationId;
  }
  if (context.orgId) {
    normalized.orgId = context.orgId;
  }

  // Copy other fields
  Object.keys(context).forEach((key) => {
    if (key !== "organizationId" && key !== "orgId" && key !== "correlationId") {
      normalized[key] = context[key];
    }
  });

  return normalized;
}

// Export logger instance for advanced usage
export { logger };

// Export default for convenience
export default {
  info: logInfo,
  error: logError,
  warn: logWarn,
  debug: logDebug,
  logger,
};
