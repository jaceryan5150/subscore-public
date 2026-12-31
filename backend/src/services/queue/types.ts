/**
 * Job Queue Types
 * Defines types for different job queues and their data
 */

export enum JobType {
  ANALYZE_CONTRACT = "analyze_contract",
}

export enum JobStatus {
  WAITING = "waiting",
  ACTIVE = "active",
  COMPLETED = "completed",
  FAILED = "failed",
  DELAYED = "delayed",
}

/**
 * Contract Analysis Job Data
 */
export interface AnalyzeContractJobData {
  contractId: string;
  organizationId: string;
  userId: string;
  options?: {
    llmModel?: string;
    promptVersion?: string;
    rulesetVersion?: string;
  };
}

/**
 * Job Progress Data
 */
export interface JobProgress {
  phase: string;
  step: number;
  totalSteps: number;
  message: string;
  percentage: number;
}

/**
 * Job Result Data
 */
export interface AnalyzeContractJobResult {
  analysisId: string;
  contractId: string;
  status: "success" | "partial" | "failed";
  completedPhases: string[];
  errors?: string[];
}
