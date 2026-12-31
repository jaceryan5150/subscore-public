/**
 * Sentry Configuration
 * Error tracking and performance monitoring for production
 */

import * as Sentry from "@sentry/node";
import { nodeProfilingIntegration } from "@sentry/profiling-node";
import type { Express } from "express";

const SENTRY_DSN = process.env.SENTRY_DSN;
const NODE_ENV = process.env.NODE_ENV || "development";
const SENTRY_ENVIRONMENT = process.env.SENTRY_ENVIRONMENT || NODE_ENV;
const SENTRY_RELEASE =
  process.env.SENTRY_RELEASE ||
  `subscore-backend@${process.env.npm_package_version || "unknown"}`;

/**
 * Initialize Sentry with Express integration
 * Must be called before any other middleware
 */
export function initializeSentry(app: Express): void {
  // Only initialize Sentry if DSN is provided
  if (!SENTRY_DSN) {
    if (NODE_ENV === "production") {
      console.warn(
        "[Sentry] Warning: SENTRY_DSN not configured in production environment",
      );
    } else {
      console.log("[Sentry] Skipped - SENTRY_DSN not configured");
    }
    return;
  }

  console.log(`[Sentry] Initializing in ${SENTRY_ENVIRONMENT} environment`);

  Sentry.init({
    dsn: SENTRY_DSN,
    environment: SENTRY_ENVIRONMENT,
    release: SENTRY_RELEASE,

    // Performance Monitoring
    tracesSampleRate: NODE_ENV === "production" ? 0.1 : 1.0, // 10% in prod, 100% in dev

    // Profiling
    profilesSampleRate: NODE_ENV === "production" ? 0.1 : 1.0,

    integrations: [
      // Express integration for automatic error capture
      Sentry.httpIntegration(),

      // Profiling integration
      nodeProfilingIntegration(),

      // PostgreSQL integration
      Sentry.prismaIntegration(),
    ],

    // Error filtering
    beforeSend(event, hint) {
      // Don't send errors in test environment
      if (NODE_ENV === "test") {
        return null;
      }

      // Filter out specific error types
      const error = hint.originalException;

      // Don't track validation errors (4xx client errors)
      if (error && typeof error === "object" && "statusCode" in error) {
        const statusCode = (error as { statusCode: number }).statusCode;
        if (statusCode >= 400 && statusCode < 500) {
          return null;
        }
      }

      return event;
    },

    // Tag all events with useful metadata
    initialScope: {
      tags: {
        service: "subscore-backend",
        nodeVersion: process.version,
      },
    },
  });

  // Sentry middleware for Express (v10+ API)
  // This sets up request handling automatically
  Sentry.setupExpressErrorHandler(app);

  console.log("[Sentry] Initialized successfully");
}

/**
 * Error handler middleware - must be added AFTER all routes
 * and BEFORE other error handlers
 */
export function sentryErrorHandler(): (req: any, res: any, next: any) => void {
  // Return a no-op middleware - error handling is done by setupExpressErrorHandler
  // This function is kept for backward compatibility with existing code
  return (_req: any, _res: any, next: any) => next();
}

/**
 * Manually capture an exception
 */
export function captureException(
  error: Error,
  context?: Record<string, unknown>,
): void {
  if (context) {
    Sentry.captureException(error, { extra: context });
  } else {
    Sentry.captureException(error);
  }
}

/**
 * Manually capture a message
 */
export function captureMessage(
  message: string,
  level: Sentry.SeverityLevel = "info",
): void {
  Sentry.captureMessage(message, level);
}

/**
 * Add user context to error reports
 */
export function setUser(user: {
  id: string;
  email?: string;
  organizationId?: string;
}): void {
  Sentry.setUser({
    id: user.id,
    email: user.email,
    organizationId: user.organizationId,
  });
}

/**
 * Clear user context (e.g., on logout)
 */
export function clearUser(): void {
  Sentry.setUser(null);
}

/**
 * Create a transaction for performance monitoring
 * Note: In Sentry v10+, use startSpan instead of startTransaction
 */
export function startTransaction(_name: string, _op: string): any {
  // In Sentry v10+, transactions are automatically created
  // Return a no-op object for backward compatibility
  return {
    finish: () => {},
    setName: () => {},
    setStatus: () => {},
    startChild: () => ({ finish: () => {} }),
  };
}

/**
 * Add breadcrumb for debugging
 */
export function addBreadcrumb(
  message: string,
  data?: Record<string, unknown>,
): void {
  Sentry.addBreadcrumb({
    message,
    data,
    level: "info",
  });
}
