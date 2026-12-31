/**
 * Error Handling Middleware
 * Centralized error handling for the Express application
 */

import { Request, Response, NextFunction } from "express";
import { logger } from "../lib/logger";

/**
 * 404 Not Found Handler
 * Handles requests to non-existent routes
 */
export function notFoundHandler(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  const error = new Error(`Not Found - ${req.originalUrl}`);
  res.status(404);
  next(error);
}

/**
 * Global Error Handler
 * Catches all errors and sends appropriate response
 */
export function errorHandler(
  err: Error & { statusCode?: number; status?: number },
  req: Request,
  res: Response,
  _next: NextFunction,
): void {
  // Determine status code
  const statusCode = err.statusCode || err.status || res.statusCode || 500;

  // Log error with correlation ID
  logger.error("Error occurred", {
    correlationId: req.correlationId,
    error: err.message,
    stack: process.env.NODE_ENV === "development" ? err.stack : undefined,
    path: req.path,
    method: req.method,
  });

  // Send error response
  res.status(statusCode).json({
    error: {
      message: err.message || "Internal Server Error",
      ...(process.env.NODE_ENV === "development" && { stack: err.stack }),
      correlationId: req.correlationId,
    },
  });
}
