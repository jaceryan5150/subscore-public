/**
 * Auth Service Interface
 * Defines the contract for authentication operations
 */

import type { User, Organization } from "../domain";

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

export interface PasswordValidationResult {
    valid: boolean;
    errors: string[];
}

export interface IAuthService {
    /**
     * Hash a password using bcrypt
     */
    hashPassword(password: string): Promise<string>;

    /**
     * Verify a password against a hash
     */
    verifyPassword(password: string, hash: string): Promise<boolean>;

    /**
     * Generate JWT access token from payload
     */
    generateAccessToken(payload: JwtPayload): string;

    /**
     * Generate auth tokens for a user
     */
    generateTokens(user: User): AuthTokens;

    /**
     * Verify and decode JWT token
     * @throws Error if token is invalid or expired
     */
    verifyToken(token: string): JwtPayload;

    /**
     * Extract token from Authorization header
     */
    extractTokenFromHeader(authorizationHeader?: string): string | null;

    /**
     * Extract token from cookies
     */
    extractTokenFromCookie(cookies?: Record<string, string>): string | null;

    /**
     * Validate password strength
     */
    validatePassword(password: string): PasswordValidationResult;

    /**
     * Validate email format
     */
    validateEmail(email: string): boolean;
}
