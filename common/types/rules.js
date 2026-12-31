"use strict";
/**
 * SUBSCORE APP - Rules Engine Types
 * Defines the schema for contract analysis rules
 * Rules are versioned and stored as JSON in the database
 */
Object.defineProperty(exports, "__esModule", { value: true });
exports.CLAUSE_CATEGORIES = exports.COMMON_RISK_TAGS = void 0;
// ========================================
// Exported Constants
// ========================================
/**
 * Common risk tags used across rules
 */
exports.COMMON_RISK_TAGS = {
    SHIFTED_RISK: "shifted-risk",
    CASH_FLOW_RISK: "cash-flow-risk",
    SCHEDULE_RISK: "schedule-risk",
    LIABILITY_RISK: "liability-risk",
    SCOPE_CREEP: "scope-creep",
    PAYMENT_DELAY: "payment-delay",
    UNFAIR_TERMINATION: "unfair-termination",
    BROAD_INDEMNITY: "broad-indemnity",
    HARSH_LDS: "harsh-liquidated-damages",
    MISSING_PROTECTION: "missing-protection",
};
/**
 * Common clause categories
 */
exports.CLAUSE_CATEGORIES = {
    RISK_ALLOCATION: "risk_allocation",
    PAYMENT_TERMS: "payment_terms",
    TIME_SCHEDULE: "time_schedule",
    SCOPE_CHANGES: "scope_changes",
    TERMINATION: "termination",
    DISPUTE: "dispute_resolution",
    INSURANCE: "insurance_requirements",
    WARRANTY: "warranty_obligations",
};
