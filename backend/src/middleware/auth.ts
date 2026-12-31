/**
 * Auth Middleware
 * Verifies JWT tokens and injects user context into requests
 */

import type { Request, Response, NextFunction } from "express";
import { authService } from "../services/auth/authService";
import type { JwtPayload } from "../services/auth/authService";
import { setUser } from "../config/sentry";

// ========================================
// Extend Express Request type
// ========================================

/* eslint-disable @typescript-eslint/no-namespace */
declare global {
  namespace Express {
    interface Request {
      user?: JwtPayload;
      cookies?: Record<string, string>;
    }
  }
}
/* eslint-enable @typescript-eslint/no-namespace */

// ========================================
// Auth Middleware
// ========================================

/**
 * Require authentication
 * Verifies JWT token and attaches user context to req.user
 */
export function requireAuth(req: Request, res: Response, next: NextFunction) {
  try {
    // Extract token from Authorization header or httpOnly cookie
    const token =
      authService.extractTokenFromHeader(req.headers.authorization) ||
      authService.extractTokenFromCookie(req.cookies);

    if (!token) {
      return res.status(401).json({
        error: "Authentication required",
        message: "No token provided",
      });
    }

    // Verify and decode token
    const payload = authService.verifyToken(token);

    // Attach user context to request
    req.user = payload;

    // Set Sentry user context for error tracking
    setUser({
      id: payload.userId,
      email: payload.email,
      organizationId: payload.organizationId,
    });

    next();
  } catch (error) {
    if (error instanceof Error) {
      return res.status(401).json({
        error: "Authentication failed",
        message: error.message,
      });
    }

    return res.status(401).json({
      error: "Authentication failed",
      message: "Invalid token",
    });
  }
}

/**
 * Optional authentication
 * Verifies token if present, but doesn't require it
 */
export function optionalAuth(req: Request, res: Response, next: NextFunction) {
  try {
    const token =
      authService.extractTokenFromHeader(req.headers.authorization) ||
      authService.extractTokenFromCookie(req.cookies);

    if (token) {
      const payload = authService.verifyToken(token);
      req.user = payload;
    }

    next();
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
  } catch (_error) {
    // Token is invalid, but we don't fail the request
    next();
  }
}

/**
 * Require admin role
 * Must be used after requireAuth
 */
export function requireAdmin(req: Request, res: Response, next: NextFunction) {
  if (!req.user) {
    return res.status(401).json({
      error: "Authentication required",
    });
  }

  if (req.user.role !== "admin") {
    return res.status(403).json({
      error: "Forbidden",
      message: "Admin access required",
    });
  }

  next();
}

/**
 * Ensure organization scoping
 * Validates that the resource belongs to the user's organization
 * Usage: Add organizationId to req.params or req.body
 */
export function requireOrgAccess(
  req: Request,
  res: Response,
  next: NextFunction,
) {
  if (!req.user) {
    return res.status(401).json({
      error: "Authentication required",
    });
  }

  // Check if organizationId is in params or body
  const organizationId = req.params.organizationId || req.body.organizationId;

  if (organizationId && organizationId !== req.user.organizationId) {
    return res.status(403).json({
      error: "Forbidden",
      message: "Access denied to this organization's resources",
    });
  }

  next();
}
