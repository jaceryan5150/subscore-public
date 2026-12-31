/**
 * Auth Service
 * Handles password hashing, JWT generation, and token verification
 * No direct database access - uses repositories
 */

import bcrypt from "bcrypt";
import jwt from "jsonwebtoken";
import type { User, Organization } from "@subscore/common";

// ========================================
// Configuration
// ========================================

// Fail closed on a missing signing secret. A committed default would let anyone
// reading this (public) source forge a token for any organization — a total auth
// + tenant-isolation bypass. Allow-list the safe fallback (only explicit
// development/test) rather than deny-list production, so an unset or unknown
// NODE_ENV also fails closed. (server.ts enforces JWT_SECRET via validateEnv() in
// ALL environments; this in-module guard matches that for alternate entrypoints.)
const JWT_SECRET: string = (() => {
  const secret = process.env.JWT_SECRET;
  if (secret && secret.length > 0) return secret;
  const env = process.env.NODE_ENV;
  if (env === "development" || env === "test") {
    return "dev-only-insecure-secret-do-not-use-in-production";
  }
  throw new Error(
    "JWT_SECRET is required (no safe default outside development/test). Refusing to start.",
  );
})();
const JWT_EXPIRES_IN: string = process.env.JWT_EXPIRES_IN || "1d";
const BCRYPT_SALT_ROUNDS = 10;

// ========================================
// Types
// ========================================

export interface JwtPayload {
  userId: string;
  organizationId: string;
  email: string;
  role: string;
}

export interface AuthTokens {
  accessToken: string;
  expiresIn: string;
}

export interface CookieTokenOptions {
  httpOnly: boolean;
  secure: boolean;
  sameSite: "lax" | "strict" | "none";
  maxAgeMs: number;
}

// ========================================
// Auth Service
// ========================================

export class AuthService {
  /**
   * Hash a password using bcrypt
   */
  async hashPassword(password: string): Promise<string> {
    return bcrypt.hash(password, BCRYPT_SALT_ROUNDS);
  }

  /**
   * Verify a password against a hash
   */
  async verifyPassword(password: string, hash: string): Promise<boolean> {
    return bcrypt.compare(password, hash);
  }

  /**
   * Generate JWT access token
   */
  generateAccessToken(payload: JwtPayload): string {
    return jwt.sign(payload, JWT_SECRET, {
      expiresIn: JWT_EXPIRES_IN,
    } as jwt.SignOptions);
  }

  /**
   * Generate auth tokens (for now just access token, can add refresh later)
   */
  generateTokens(user: User): AuthTokens {
    const payload: JwtPayload = {
      userId: user.id,
      organizationId: user.organizationId,
      email: user.email,
      role: user.role,
    };

    const accessToken = this.generateAccessToken(payload);

    return {
      accessToken,
      expiresIn: JWT_EXPIRES_IN,
    };
  }

  /**
   * Verify and decode JWT token
   */
  verifyToken(token: string): JwtPayload {
    try {
      const decoded = jwt.verify(token, JWT_SECRET) as JwtPayload;
      return decoded;
    } catch (error) {
      if (error instanceof jwt.JsonWebTokenError) {
        throw new Error("Invalid token");
      }
      if (error instanceof jwt.TokenExpiredError) {
        throw new Error("Token expired");
      }
      throw new Error("Token verification failed");
    }
  }

  /**
   * Extract token from Authorization header
   */
  extractTokenFromHeader(authorizationHeader?: string): string | null {
    if (!authorizationHeader) {
      return null;
    }

    const parts = authorizationHeader.split(" ");
    if (parts.length !== 2 || parts[0] !== "Bearer") {
      return null;
    }

    return parts[1];
  }

  /**
   * Extract token from cookies
   */
  extractTokenFromCookie(cookies?: Record<string, string>): string | null {
    if (!cookies) return null;
    return cookies["accessToken"] || null;
  }

  /**
   * Validate password strength
   */
  validatePassword(password: string): { valid: boolean; errors: string[] } {
    const errors: string[] = [];

    if (password.length < 8) {
      errors.push("Password must be at least 8 characters long");
    }

    if (!/[A-Z]/.test(password)) {
      errors.push("Password must contain at least one uppercase letter");
    }

    if (!/[a-z]/.test(password)) {
      errors.push("Password must contain at least one lowercase letter");
    }

    if (!/[0-9]/.test(password)) {
      errors.push("Password must contain at least one number");
    }

    return {
      valid: errors.length === 0,
      errors,
    };
  }

  /**
   * Validate email format
   */
  validateEmail(email: string): boolean {
    const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
    return emailRegex.test(email);
  }
}

// Export singleton instance
export const authService = new AuthService();
