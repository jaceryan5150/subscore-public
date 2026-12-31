/**
 * SUBSCORE APP - Agent State Types
 * Shared state schema for the contract review agent graph
 * Used by all agents during analysis pipeline
 */

import type { RiskLevel, ClauseType, ContractFileMeta, ClauseFeedback } from "./domain";

// ========================================
// Risk Profile Configuration
// ========================================

export interface RiskProfile {
  overallTolerance: RiskLevel;
  maxLiabilityMultiple?: number; // e.g., 1x, 2x contract value
  cashFlowSensitivity?: RiskLevel;
  scheduleSensitivity?: RiskLevel;
}

// ========================================
// Contract Review Context
// ========================================

export interface ContractReviewContext {
  organizationId: string;
  userId: string;
  contractId: string;
  analysisId?: string; // Database ID of the analysis record
  runId?: string; // Unique ID for this analysis run
  riskProfile?: RiskProfile;
  riskProfileLevel?: RiskLevel; // Shorthand for riskProfile.overallTolerance
  jurisdiction?: string; // e.g., "California", "New York"
  trade?: string; // e.g., "electrical", "drywall", "HVAC"
  projectType?: string; // e.g., "hospital", "school", "commercial"
  startedAt?: string; // ISO timestamp when analysis started
}

// ========================================
// Contract Structure
// ========================================

export interface ContractPage {
  pageNumber: number;
  text: string;
}

// Simplified page format used by agents
export interface SimplePage {
  number: number;
  text: string;
}

export interface ContractSection {
  sectionId?: string;
  heading?: string;
  pageStart?: number;
  pageEnd?: number;
  text: string;
  startIndex?: number;
  endIndex?: number;
}

export interface ContractStructure {
  pages: ContractPage[];
  sections: ContractSection[];
}

export interface ContractData {
  id?: string; // Contract database ID
  fileMeta: ContractFileMeta;
  rawText?: string; // Whole document text
  structure?: ContractStructure;
  // Simplified page/section arrays used by agents
  pages?: SimplePage[];
  sections?: ContractSection[];
  // Contract metadata (from upload)
  title?: string;
  gcName?: string; // General Contractor name
  projectName?: string;
}

// ========================================
// Clause State (per-clause data)
// ========================================

export interface ClauseState {
  id?: string; // Database ID (used by agents)
  clauseId?: string; // Internal ID for this run (legacy)
  sectionId?: string; // Link back to contract.structure.sections
  index: number; // Order in document
  heading?: string;
  pageStart?: number;
  pageEnd?: number;
  text: string;

  // Classification (from Clause Typing Agent)
  clauseType?: ClauseType;
  subType?: string; // e.g., "broad_indemnity", "pay_if_paid"

  // LLM risk assessment (from Risk Assessment Agent)
  llmRiskLevel?: RiskLevel;
  llmRiskScore?: number; // 0–100
  llmExplanation?: string;

  // Rules engine adjustments (from Risk Assessment Agent)
  ruleHits?: string[]; // ["broad-indemnity", "pay-if-paid"]
  tags?: string[]; // ["shifted-risk", "cash-flow-risk"]
  adjustedRiskScore?: number;
  adjustedRiskLevel?: RiskLevel;

  // Negotiation agent output (Phase 2+)
  suggestedRevision?: string;
  negotiationTalkingPoints?: string;
  negotiationPoints?: string; // Alias for negotiationTalkingPoints

  // QA / consistency agent output (Phase 2+)
  qaFlags?: string[]; // ["inconsistent_with_insurance", "missing_cap"]
}

export interface ClausesData {
  items: ClauseState[];
  totalCount?: number; // Total number of clauses identified
}

// ========================================
// Analysis Aggregate State
// ========================================

export type AnalysisStatusType =
  | "not_started"
  | "in_progress"
  | "completed"
  | "failed";

export interface AnalysisData {
  status?: AnalysisStatusType;
  overallRiskScore?: number; // 0–100
  overallRiskLevel?: RiskLevel;
  mainThemes?: string[]; // e.g., ["Broad indemnity", "Harsh pay-if-paid"]
  summaryText?: string;
  errors?: string[];
  escalationLevel?: EscalationLevelType; // Copied from recommendations for convenience
}

// ========================================
// Recommendations
// ========================================

export type EscalationLevelType =
  | "none"
  | "recommended_counsel_review"
  | "mandatory_counsel_review";

export type NegotiationPriority = "high" | "medium" | "low";

export interface NegotiationPriorityItem {
  clauseId: string;
  clauseIndex: number;
  priority: NegotiationPriority;
  reasons: string[];
}

export interface RecommendationsData {
  escalationLevel?: EscalationLevelType;
  negotiationStrategyNotes?: string; // "Focus on 4 clauses: indemnity, LDs…"
  negotiationPriorities?: string[] | NegotiationPriorityItem[]; // Ordered list of clause IDs to prioritize
  acceptableRisks?: string[]; // Risks deemed acceptable
  redlineItems?: string[]; // Items to be redlined
}

// ========================================
// Human Feedback
// ========================================
// Using ClauseFeedback from domain.ts

export interface FeedbackData {
  items?: ClauseFeedback[];
  clauseFeedback?: any[]; // Feedback on individual clauses
  overallFeedback?: any[]; // Feedback on overall analysis
}

// ========================================
// System State (orchestration & runtime)
// ========================================

export type AnalysisPhase =
  | "init"
  | "parsing"
  | "clause_typing"
  | "risk_assessment"
  | "negotiation"
  | "qa_consistency"
  | "summarization"
  | "completed"
  | "failed";

// Phase progress tracking object
export interface PhaseProgress {
  parsing: number;
  typing: number;
  riskAssessment: number;
  negotiation: number;
  qa: number;
  summarization: number;
}

export interface AgentLog {
  // New format (used by agents)
  timestamp?: string;
  agent?: string;
  level?: string; // "info", "warn", "error"
  message: string;
  // Legacy format
  phase?: string;
  agentName?: string;
  error?: boolean;
}

export interface AgentError {
  agent: string;
  message: string;
  timestamp: string;
}

export interface SystemData {
  currentPhase?: AnalysisPhase;
  currentAgent?: string; // Name of currently running agent
  phaseProgress?: number | PhaseProgress; // Progress percentage (0-100) or per-phase object
  startedAt?: string;
  updatedAt?: string;
  agentLogs?: AgentLog[];
  logs?: AgentLog[]; // Alias for agentLogs
  errors?: (string | AgentError)[]; // Error messages collected during run
}

// ========================================
// Contract Review State (shared state object)
// ========================================

/**
 * ContractReviewState
 *
 * The single source of truth for one contract analysis run.
 * All agents read from and write to this shared state.
 * State is checkpointed after each agent phase for resume/replay.
 */
export interface ContractReviewState {
  // Who / what is being analyzed
  context: ContractReviewContext;

  // Raw input + parsing results
  contract: ContractData;

  // Clause list, progressively enriched
  clauses: ClausesData;

  // Aggregate analysis for the whole contract
  analysis: AnalysisData;

  // Recommendations & negotiation outputs
  recommendations: RecommendationsData;

  // Human feedback collected during / after run
  feedback: FeedbackData;

  // Orchestration / runtime info
  system: SystemData;
}

// ========================================
// Agent Interfaces & Skill Types
// ========================================

/**
 * Base Agent Interface
 * All agents implement this interface
 */
export interface Agent<TInput = ContractReviewState, TOutput = ContractReviewState> {
  name: string;
  run(input: TInput): Promise<TOutput>;
}

/**
 * Agent Skills
 * Functions that agents can call to perform specific tasks
 */
export interface AgentSkills {
  // Storage skills
  loadContractFile(contractId: string): Promise<Buffer>;
  saveContractFile(contractId: string, buffer: Buffer): Promise<string>;

  // Parsing skills
  parsePdf(buffer: Buffer): Promise<{ pages: ContractPage[]; text: string }>;
  parseDocx(buffer: Buffer): Promise<{ pages: ContractPage[]; text: string }>;
  detectSections(text: string): Promise<ContractSection[]>;

  // LLM skills
  llmClassifyClause(text: string, heading?: string, context?: ContractReviewContext): Promise<{
    clauseType: ClauseType;
    subType?: string;
  }>;
  llmAssessClauseRisk(
    clause: ClauseState,
    context: ContractReviewContext,
    riskProfile: RiskProfile
  ): Promise<{
    riskLevel: RiskLevel;
    riskScore: number;
    explanation: string;
    redFlags?: string[];
    concernAreas?: string[];
  }>;
  llmSummarizeContract(
    clauses: ClauseState[],
    themes: string[],
    riskProfile: RiskProfile
  ): Promise<{
    summaryText: string;
    overallRiskLevel: RiskLevel;
    overallRiskScore: number;
    mainThemes: string[];
  }>;

  // Rules engine skills
  applyRules(clause: ClauseState, rulesetVersion?: string): Promise<{
    ruleHits: string[];
    tags: string[];
    riskAdjustment: number;
    explanation?: string;
  }>;
  checkCrossClausePatterns(clauses: ClauseState[], context: ContractReviewContext): Promise<{
    perClauseFlags: Map<string, string[]>;
    globalThemes: string[];
  }>;

  // Database skills
  persistState(state: ContractReviewState): Promise<void>;
  loadLatestCheckpoint(runId: string): Promise<ContractReviewState | null>;
  saveCheckpoint(runId: string, phase: string, state: ContractReviewState): Promise<void>;
}

// ========================================
// Agent Run Configuration
// ========================================

export interface AgentRunConfig {
  maxRetries: number;
  timeoutMs: number;
  fallbackBehavior: "fail" | "skip" | "use_default";
}

export const DEFAULT_AGENT_CONFIG: AgentRunConfig = {
  maxRetries: 3,
  timeoutMs: 30000, // 30 seconds
  fallbackBehavior: "fail",
};

// ========================================
// Type Aliases (for backwards compatibility)
// ========================================

/**
 * ClauseData - Alias for ClauseState
 * Some agents import ClauseData, so we provide this alias
 */
export type ClauseData = ClauseState;
