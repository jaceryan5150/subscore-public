/**
 * Auth Routes
 * Defines auth API routes
 */

import { Router } from "express";
import * as authController from "./authController";
import { requireAuth } from "../../middleware/auth";
import { authLimiter } from "../../middleware/rateLimiter";
import { validateSignup, validateLogin } from "../../middleware/validation";

const router = Router();

// Public routes (no auth required)
// Apply strict rate limiting to prevent brute force attacks
router.post("/signup", authLimiter, validateSignup, authController.signup);
router.post("/login", authLimiter, validateLogin, authController.login);
router.post("/logout", authController.logout);

// Admin routes (protected by admin secret, not JWT)
router.post("/reset-password", authLimiter, authController.resetPassword);
router.post("/update-profile", authLimiter, authController.updateProfile);

// Protected routes (auth required)
router.get("/me", requireAuth, authController.me);

export default router;
