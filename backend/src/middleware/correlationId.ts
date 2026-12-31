/**
 * Correlation ID Middleware
 * Adds a unique correlation ID to each request for tracing and logging
 */

import { Request, Response, NextFunction } from "express";
import { randomUUID } from "crypto";

/**
 * Generate a new correlation ID for contexts without request object
 */
export function getCorrelationId(): string {
  return randomUUID();
}

// Extend Express Request type to include correlationId
declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express {
    interface Request {
      correlationId?: string;
    }
  }
}

export function correlationIdMiddleware(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  // Use existing correlation ID from header, or generate new one
  const correlationId =
    (req.headers["x-correlation-id"] as string) || randomUUID();

  // Attach to request object
  req.correlationId = correlationId;

  // Add to response headers for client-side tracing
  res.setHeader("x-correlation-id", correlationId);

  next();
}
