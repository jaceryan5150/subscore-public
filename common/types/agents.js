"use strict";
/**
 * SUBSCORE APP - Agent State Types
 * Shared state schema for the contract review agent graph
 * Used by all agents during analysis pipeline
 */
Object.defineProperty(exports, "__esModule", { value: true });
exports.DEFAULT_AGENT_CONFIG = void 0;
exports.DEFAULT_AGENT_CONFIG = {
    maxRetries: 3,
    timeoutMs: 30000, // 30 seconds
    fallbackBehavior: "fail",
};
