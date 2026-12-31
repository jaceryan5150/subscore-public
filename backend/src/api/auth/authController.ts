/**
 * Auth Controller
 * HTTP handlers for authentication endpoints
 * Delegates business logic to authService and repositories
 */

import type { Request, Response } from "express";
import { authService } from "../../services/auth/authService";
import {
  userRepository,
  organizationRepository,
} from "../../db/repositories";
import type { SignupRequest, LoginRequest, AuthResponse } from "@subscore/common";

const ACCESS_TOKEN_COOKIE = "accessToken";
const isProd = process.env.NODE_ENV === "production";

function expiresInToMs(expiresIn: string): number {
  const match = expiresIn.match(/^(\d+)([smhd])$/);
  if (!match) {
    return 24 * 60 * 60 * 1000; // fallback 1 day
  }
  const value = parseInt(match[1], 10);
  const unit = match[2];
  switch (unit) {
    case "s":
      return value * 1000;
    case "m":
      return value * 60 * 1000;
    case "h":
      return value * 60 * 60 * 1000;
    case "d":
      return value * 24 * 60 * 60 * 1000;
    default:
      return 24 * 60 * 60 * 1000;
  }
}

function setAuthCookie(res: Response, token: string, expiresIn: string) {
  const maxAge = expiresInToMs(expiresIn);
  res.cookie(ACCESS_TOKEN_COOKIE, token, {
    httpOnly: true,
    secure: isProd,
    sameSite: isProd ? "none" : "lax",
    maxAge,
    path: "/",
  });
}

// ========================================
// Signup
// ========================================

export async function signup(req: Request, res: Response) {
  try {
    const { email, password, organizationName, firstName, lastName } =
      req.body as SignupRequest;

    // Validate input
    if (!email || !password || !organizationName) {
      return res.status(400).json({
        error: "Missing required fields",
        details: "email, password, and organizationName are required",
      });
    }

    // Validate email format
    if (!authService.validateEmail(email)) {
      return res.status(400).json({
        error: "Invalid email format",
      });
    }

    // Validate password strength
    const passwordValidation = authService.validatePassword(password);
    if (!passwordValidation.valid) {
      return res.status(400).json({
        error: "Password does not meet requirements",
        details: passwordValidation.errors,
      });
    }

    // Check if email already exists
    const emailExists = await userRepository.emailExists(email);
    if (emailExists) {
      return res.status(409).json({
        error: "Email already registered",
      });
    }

    // Create organization
    const organization = await organizationRepository.create({
      name: organizationName,
    });

    // Hash password
    const hashedPassword = await authService.hashPassword(password);

    // Create user (admin of the new org)
    const user = await userRepository.create({
      organizationId: organization.id,
      email,
      hashedPassword,
      role: "admin",
      firstName,
      lastName,
    });

    // Generate tokens
    const tokens = authService.generateTokens(user);

    setAuthCookie(res, tokens.accessToken, tokens.expiresIn);

    // Return auth response
    const response: AuthResponse = {
      user,
      organization,
      accessToken: tokens.accessToken,
    };

    res.status(201).json(response);
  } catch (error) {
    console.error("Signup error:", error);
    res.status(500).json({
      error: "Internal server error",
      message: "Failed to create account",
    });
  }
}

// ========================================
// Login
// ========================================

export async function login(req: Request, res: Response) {
  try {
    const { email, password } = req.body as LoginRequest;

    // Validate input
    if (!email || !password) {
      return res.status(400).json({
        error: "Missing required fields",
        details: "email and password are required",
      });
    }

    // Find user by email
    const userWithPassword = await userRepository.findByEmail(email);
    if (!userWithPassword) {
      return res.status(401).json({
        error: "Invalid credentials",
      });
    }

    // Verify password
    const passwordValid = await authService.verifyPassword(
      password,
      userWithPassword.hashedPassword
    );
    if (!passwordValid) {
      return res.status(401).json({
        error: "Invalid credentials",
      });
    }

    // Update last login time
    await userRepository.updateLastLogin(userWithPassword.id);

    // Get organization
    const organization = await organizationRepository.findById(
      userWithPassword.organizationId
    );
    if (!organization) {
      return res.status(500).json({
        error: "Organization not found",
      });
    }

    // Remove hashed password from user object
    // eslint-disable-next-line @typescript-eslint/no-unused-vars
    const { hashedPassword: _pwd, ...user } = userWithPassword;

    // Generate tokens
    const tokens = authService.generateTokens(user);

    setAuthCookie(res, tokens.accessToken, tokens.expiresIn);

    // Return auth response
    const response: AuthResponse = {
      user,
      organization,
      accessToken: tokens.accessToken,
    };

    res.status(200).json(response);
  } catch (error) {
    console.error("Login error:", error);
    res.status(500).json({
      error: "Internal server error",
      message: "Failed to login",
    });
  }
}

// ========================================
// Logout
// ========================================

export async function logout(req: Request, res: Response) {
  // For JWT-based auth, logout is primarily client-side (delete token)
  // Server-side logout would require token blacklisting (Phase 2+)
  res.clearCookie(ACCESS_TOKEN_COOKIE, {
    httpOnly: true,
    secure: isProd,
    sameSite: isProd ? "none" : "lax",
    path: "/",
  });
  res.status(200).json({
    message: "Logged out successfully",
  });
}

// ========================================
// Reset Password (Admin/Direct Reset)
// ========================================

export async function resetPassword(req: Request, res: Response) {
  try {
    const { email, newPassword, adminSecret } = req.body;

    // Validate admin secret (simple protection for direct reset)
    const ADMIN_RESET_SECRET = process.env.ADMIN_RESET_SECRET;
    if (!ADMIN_RESET_SECRET || adminSecret !== ADMIN_RESET_SECRET) {
      return res.status(403).json({
        error: "Invalid admin secret",
      });
    }

    // Validate input
    if (!email || !newPassword) {
      return res.status(400).json({
        error: "Missing required fields",
        details: "email and newPassword are required",
      });
    }

    // Validate password strength
    const passwordValidation = authService.validatePassword(newPassword);
    if (!passwordValidation.valid) {
      return res.status(400).json({
        error: "Password does not meet requirements",
        details: passwordValidation.errors,
      });
    }

    // Find user by email
    const user = await userRepository.findByEmail(email);
    if (!user) {
      return res.status(404).json({
        error: "User not found",
      });
    }

    // Hash new password and update
    const hashedPassword = await authService.hashPassword(newPassword);
    await userRepository.update(user.id, { hashedPassword });

    console.log(`[Auth] Password reset for user: ${email}`);

    res.status(200).json({
      message: "Password reset successfully",
      email,
    });
  } catch (error) {
    console.error("Password reset error:", error);
    res.status(500).json({
      error: "Internal server error",
      message: "Failed to reset password",
    });
  }
}

// ========================================
// Update User Profile (Admin)
// ========================================

export async function updateProfile(req: Request, res: Response) {
  try {
    const { email, firstName, lastName, adminSecret } = req.body;

    // Validate admin secret
    const ADMIN_RESET_SECRET = process.env.ADMIN_RESET_SECRET;
    if (!ADMIN_RESET_SECRET || adminSecret !== ADMIN_RESET_SECRET) {
      return res.status(403).json({
        error: "Invalid admin secret",
      });
    }

    // Validate input
    if (!email) {
      return res.status(400).json({
        error: "Missing required fields",
        details: "email is required",
      });
    }

    // Find user by email
    const user = await userRepository.findByEmail(email);
    if (!user) {
      return res.status(404).json({
        error: "User not found",
      });
    }

    // Update profile
    const updateData: { firstName?: string; lastName?: string } = {};
    if (firstName !== undefined) updateData.firstName = firstName;
    if (lastName !== undefined) updateData.lastName = lastName;

    const updatedUser = await userRepository.update(user.id, updateData);

    console.log(`[Auth] Profile updated for user: ${email}`);

    res.status(200).json({
      message: "Profile updated successfully",
      user: updatedUser,
    });
  } catch (error) {
    console.error("Profile update error:", error);
    res.status(500).json({
      error: "Internal server error",
      message: "Failed to update profile",
    });
  }
}

// ========================================
// Get Current User
// ========================================

export async function me(req: Request, res: Response) {
  try {
    // User is already authenticated and attached to req by auth middleware
    const userId = (req as any).user?.userId;

    if (!userId) {
      return res.status(401).json({
        error: "Not authenticated",
      });
    }

    // Get user with organization
    const userWithOrg = await userRepository.findByIdWithOrganization(userId);

    if (!userWithOrg) {
      return res.status(404).json({
        error: "User not found",
      });
    }

    const { organization, ...user } = userWithOrg;

    const response: AuthResponse = {
      user,
      organization,
      accessToken: "", // Client already has token
    };

    res.status(200).json(response);
  } catch (error) {
    console.error("Get current user error:", error);
    res.status(500).json({
      error: "Internal server error",
      message: "Failed to get current user",
    });
  }
}
