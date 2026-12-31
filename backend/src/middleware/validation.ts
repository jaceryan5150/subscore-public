/**
 * Input Validation Middleware
 *
 * Provides validation and sanitization for user inputs
 * using express-validator to prevent injection attacks and data corruption.
 */

import { body, validationResult } from "express-validator";
import { Request, Response, NextFunction } from "express";

/**
 * Middleware to check validation results and return errors
 */
export const validateRequest = (
  req: Request,
  res: Response,
  next: NextFunction
) => {
  const errors = validationResult(req);
  if (!errors.isEmpty()) {
    return res.status(400).json({
      error: "Validation failed",
      details: errors.array(),
    });
  }
  next();
};

/**
 * Validation rules for user signup
 */
export const validateSignup = [
  body("email")
    .trim()
    .isEmail()
    .withMessage("Must be a valid email address")
    .normalizeEmail()
    .escape(),

  body("password")
    .isLength({ min: 8 })
    .withMessage("Password must be at least 8 characters long")
    .matches(/[A-Z]/)
    .withMessage("Password must contain at least one uppercase letter")
    .matches(/[a-z]/)
    .withMessage("Password must contain at least one lowercase letter")
    .matches(/[0-9]/)
    .withMessage("Password must contain at least one number"),

  body("organizationName")
    .trim()
    .isLength({ min: 2, max: 100 })
    .withMessage("Organization name must be between 2 and 100 characters")
    .escape(),

  validateRequest,
];

/**
 * Validation rules for user login
 */
export const validateLogin = [
  body("email")
    .trim()
    .isEmail()
    .withMessage("Must be a valid email address")
    .normalizeEmail()
    .escape(),

  body("password")
    .notEmpty()
    .withMessage("Password is required"),

  validateRequest,
];

/**
 * Validation rules for contract upload metadata
 */
export const validateContractUpload = [
  body("generalContractorName")
    .optional()
    .trim()
    .isLength({ max: 200 })
    .withMessage("General contractor name must not exceed 200 characters")
    .escape(),

  body("projectName")
    .optional()
    .trim()
    .isLength({ max: 200 })
    .withMessage("Project name must not exceed 200 characters")
    .escape(),

  body("projectLocation")
    .optional()
    .trim()
    .isLength({ max: 200 })
    .withMessage("Project location must not exceed 200 characters")
    .escape(),

  validateRequest,
];

/**
 * Validation rules for clause feedback
 */
export const validateClauseFeedback = [
  body("userRiskRating")
    .optional()
    .isIn(["LOW", "MEDIUM", "HIGH"])
    .withMessage("Risk rating must be LOW, MEDIUM, or HIGH"),

  body("userSuggestedLanguage")
    .optional()
    .trim()
    .isLength({ max: 5000 })
    .withMessage("Suggested language must not exceed 5000 characters")
    .escape(),

  body("userComment")
    .optional()
    .trim()
    .isLength({ max: 1000 })
    .withMessage("Comment must not exceed 1000 characters")
    .escape(),

  body("negotiationOutcome")
    .optional()
    .isIn(["ACCEPTED", "REJECTED", "MODIFIED", "PENDING"])
    .withMessage("Invalid negotiation outcome"),

  validateRequest,
];

/**
 * Validation rules for analysis parameters
 */
export const validateAnalysisParams = [
  body("llmModel")
    .optional()
    .trim()
    .isIn(["gpt-4", "gpt-4-turbo", "gpt-3.5-turbo"])
    .withMessage("Invalid LLM model"),

  body("promptVersion")
    .optional()
    .trim()
    .isLength({ max: 50 })
    .withMessage("Prompt version must not exceed 50 characters")
    .escape(),

  validateRequest,
];

/**
 * Sanitize and validate UUID parameters
 */
export const validateUUID = (paramName: string) => {
  return (req: Request, res: Response, next: NextFunction) => {
    const uuid = req.params[paramName];
    const uuidRegex = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

    if (!uuidRegex.test(uuid)) {
      return res.status(400).json({
        error: "Invalid ID format",
        details: `${paramName} must be a valid UUID`,
      });
    }

    next();
  };
};
