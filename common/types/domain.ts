/**
 * SUBSCORE APP - Core Domain Types
 * Shared across frontend and backend
 * Mirrors DB entities but only includes fields needed by frontend
 */

// ========================================
// Enums & Constants
// ========================================

export type RiskLevel = "low" | "medium" | "high" | "critical";

export type AnalysisStatus =
  | "not_started"
  | "in_progress"
  | "completed"
  | "failed";

export type ClauseType =
  | "indemnity"
  | "indemnification"
  | "payment"
  | "scope_of_work"
  | "schedule"
  | "liquidated_damages"
  | "termination"
  | "dispute_resolution"
  | "insurance"
  | "warranty"
  | "change_orders"
  | "safety"
  | "confidentiality"
  | "other";

export type UserRole = "admin" | "member";

export type RulesetStatus = "draft" | "active" | "deprecated";

export type EscalationLevel =
  | "none"
  | "recommended_counsel_review"
  | "mandatory_counsel_review";

// ========================================
// Organization & User
// ========================================

export interface Organization {
  id: string;
  name: string;
  industry?: string;
  annualRevenueBand?: string;
  createdAt: string;
  updatedAt: string;
}

export interface User {
  id: string;
  organizationId: string;
  email: string;
  role: UserRole;
  firstName?: string;
  lastName?: string;
  createdAt: string;
  lastLoginAt?: string;
}

// ========================================
// Contract & File Metadata
// ========================================

export interface Contract {
  id: string;
  organizationId: string;
  uploadedByUserId: string;
  projectId?: string; // Subscore connection to project
  title: string;
  gcName?: string; // General Contractor name
  projectName?: string;
  status: AnalysisStatus;
  sourceFileUrl: string;
  fileType: string; // "application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
  fileSizeBytes: number;
  createdAt: string;
  updatedAt: string;
}

export interface ContractFileMeta {
  filename: string;
  mimeType: string;
  sizeBytes: number;
  uploadedAt: string;
  sourceFileUrl?: string; // Storage URL for the original file
}

// ========================================
// Analysis
// ========================================

export interface Analysis {
  id: string;
  contractId: string;
  status: AnalysisStatus;
  overallRiskScore?: number; // 0-100
  overallRiskLevel?: RiskLevel;
  mainThemes?: string[]; // e.g., ["Broad indemnity", "Pay-if-paid clauses"]
  summaryText?: string; // Executive summary
  llmModel?: string; // e.g., "gpt-4-turbo"
  promptVersion?: string; // e.g., "1.0.0"
  rulesetVersion?: string; // e.g., "1.2.0"
  startedAt?: string;
  completedAt?: string;
  createdAt: string;
  updatedAt: string;
}

export interface AnalysisRecommendations {
  escalationLevel?: EscalationLevel;
  negotiationStrategyNotes?: string; // "Focus on 4 clauses: indemnity, LDs…"
}

// ========================================
// Clause
// ========================================

export interface Clause {
  id: string;
  analysisId: string;
  index: number; // Order in document
  heading?: string;
  text: string;
  pageStart?: number;
  pageEnd?: number;

  // Classification
  clauseType?: ClauseType;
  subType?: string; // e.g., "broad_indemnity", "pay_if_paid"

  // Extracted Parameters (Accord Project-inspired structured data)
  // JSON-stringified ClauseParameters from clauseParameters.ts
  extractedParameters?: string;
  parameterConfidence?: number; // 0-1 confidence in extraction accuracy

  // LLM risk assessment
  llmRiskLevel?: RiskLevel;
  llmRiskScore?: number; // 0-100
  llmExplanation?: string;

  // Rules engine adjustments
  ruleHits?: string[]; // ["broad-indemnity", "pay-if-paid"]
  tags?: string[]; // ["shifted-risk", "cash-flow-risk"]
  adjustedRiskScore?: number;
  adjustedRiskLevel?: RiskLevel;

  // Negotiation agent output (Phase 2+)
  suggestedRevision?: string; // DEPRECATED - use safeEditText/stretchEditText
  negotiationTalkingPoints?: string;

  // NEW: Two-tier surgical edit system
  safeEditText?: string;
  safeEditRationale?: string;
  safeEditConfidence?: number; // 0-100

  stretchEditText?: string;
  stretchEditRationale?: string;
  stretchEditConfidence?: number; // 0-100

  // Edit metadata
  editStrategy?: string; // "surgical" | "moderate" | "comprehensive"
  changedPhrases?: string[]; // ["60 days", "reasonable time"]

  // QA / consistency agent output (Phase 2+)
  qaFlags?: string[]; // ["inconsistent_with_insurance", "missing_cap"]

  createdAt: string;
  updatedAt: string;
}

// ========================================
// Ruleset
// ========================================

export interface Ruleset {
  id: string;
  version: string; // e.g., "1.0.0"
  name: string;
  rulesJson: string; // Stringified JSON of Rule[]
  status: RulesetStatus;
  createdBy?: string;
  createdAt: string;
  notes?: string;
}

// ========================================
// Feedback (Phase 2+)
// ========================================

export interface ClauseFeedback {
  id: string;
  analysisId: string;
  clauseId: string;
  userId: string;
  overrideRiskLevel?: RiskLevel;
  overrideRiskScore?: number;
  overrideText?: string; // Edited clause language
  comments?: string; // Free text explanation
  labels?: string[]; // e.g., ["acceptable_for_small_jobs", "jurisdiction-specific"]
  createdAt: string;
}

// ========================================
// Checkpoint (for state snapshots)
// ========================================

export interface AnalysisCheckpoint {
  id: string;
  analysisId: string;
  phase: string; // "parsing", "clause_typing", "risk_assessment", etc.
  stateSnapshot: string; // Stringified JSON of ContractReviewState
  createdAt: string;
}

// ========================================
// API Types - Request/Response
// ========================================

// Contract upload
export interface UploadContractRequest {
  title: string;
  gcName?: string;
  projectName?: string;
  file: File; // Frontend only (multipart)
}

export interface UploadContractResponse {
  contract: Contract;
  message: string;
}

// Contract list
export interface ListContractsResponse {
  contracts: Array<Contract & { latestAnalysis?: Analysis }>;
  total: number;
  page: number;
  limit: number;
}

// Contract detail
export interface ContractDetailResponse {
  contract: Contract;
  analysis?: Analysis;
  recommendations?: AnalysisRecommendations;
}

// Clause list
export interface ListClausesResponse {
  clauses: Clause[];
  total: number;
  page: number;
  limit: number;
}

// Auth
export interface SignupRequest {
  email: string;
  password: string;
  organizationName: string;
  firstName?: string;
  lastName?: string;
}

export interface LoginRequest {
  email: string;
  password: string;
}

export interface AuthResponse {
  user: User;
  organization: Organization;
  accessToken: string;
}

// Health check
export interface HealthStatus {
  status: string;
  timestamp: string;
  version?: string;
}

// ========================================
// Project Module
// ========================================

export type ProjectStatus =
  | "bidding"
  | "awarded"
  | "active"
  | "complete"
  | "on_hold"
  | "cancelled";

export type DailyLogStatus = "draft" | "submitted" | "approved";

export type WeatherCondition =
  | "clear"
  | "partly_cloudy"
  | "cloudy"
  | "rain"
  | "snow"
  | "windy";

export type RFIStatus = "open" | "answered" | "closed";

export type RFIPriority = "low" | "normal" | "high" | "urgent";

export type ChangeOrderStatus = "draft" | "submitted" | "approved" | "rejected";

export type DocumentCategory =
  | "plans"
  | "specs"
  | "submittals"
  | "photos"
  | "correspondence"
  | "general";

export type PayAppStatus = "draft" | "submitted" | "approved" | "paid";

export interface Project {
  id: string;
  organizationId: string;
  name: string;
  description?: string;
  status: ProjectStatus;
  projectNumber?: string;
  address?: string;
  city?: string;
  state?: string;
  zipCode?: string;

  // Key parties
  gcName?: string;
  gcContactId?: string;
  ownerName?: string;
  architectName?: string;

  // Financials
  contractAmount?: number;
  currentAmount?: number;
  retainagePercent?: number;

  // Dates
  startDate?: string;
  endDate?: string;
  awardDate?: string;
  completionDate?: string;

  createdAt: string;
  updatedAt: string;
}

export interface DailyLog {
  id: string;
  projectId: string;
  createdByUserId: string;
  logDate: string;

  weatherCondition?: WeatherCondition;
  tempHigh?: number;
  tempLow?: number;

  crewCount?: number;
  hoursWorked?: number;

  workPerformed?: string;
  materialsUsed?: string;
  equipmentUsed?: string;

  delayHours?: number;
  delayReason?: string;
  safetyIncidents?: string;

  visitors?: string;
  photoUrls: string[];
  notes?: string;
  status: DailyLogStatus;

  createdAt: string;
  updatedAt: string;
}

export interface RFI {
  id: string;
  projectId: string;
  createdByUserId: string;
  rfiNumber: number;

  subject: string;
  question: string;
  answer?: string;

  status: RFIStatus;
  priority: RFIPriority;

  assignedTo?: string;
  respondedBy?: string;

  dateSent?: string;
  dateRequired?: string;
  dateResponded?: string;

  costImpact?: number;
  scheduleImpact?: number;

  createdAt: string;
  updatedAt: string;
}

export interface ChangeOrder {
  id: string;
  projectId: string;
  createdByUserId: string;
  coNumber: number;

  title: string;
  description: string;
  reason?: string;

  status: ChangeOrderStatus;

  amount: number;
  markupPercent?: number;
  daysAdded?: number;

  submittedDate?: string;
  approvedDate?: string;
  approvedBy?: string;

  createdAt: string;
  updatedAt: string;
}

export interface ProjectDocument {
  id: string;
  projectId: string;
  uploadedByUserId: string;
  fileName: string;
  fileUrl: string;
  fileType: string;
  fileSizeBytes: number;
  category: DocumentCategory;
  description?: string;
  createdAt: string;
  updatedAt: string;
}

export interface PayApp {
  id: string;
  projectId: string;
  createdByUserId: string;
  payAppNumber: number;
  periodFrom: string;
  periodTo: string;
  scheduledValue: number;
  changeOrdersTotal: number;
  completedPrevious: number;
  completedThisPeriod: number;
  storedMaterials: number;
  totalCompleted: number;
  retainageAmount: number;
  amountDue: number;
  status: PayAppStatus;
  submittedDate?: string;
  approvedDate?: string;
  paidDate?: string;
  notes?: string;
  createdAt: string;
  updatedAt: string;
}

// ========================================
// Estimating & Bidding Module
// ========================================

export type EstimateStatus = "draft" | "in_progress" | "complete";

export type BidStatus =
  | "pending"
  | "submitted"
  | "won"
  | "lost"
  | "no_bid"
  | "withdrawn";

export type MarkupType = "overhead" | "profit" | "tax" | "escalation";

export type ContactType =
  | "architect"
  | "gc"
  | "owner"
  | "subcontractor"
  | "supplier"
  | "inspector"
  | "general";

export type CompanyType =
  | "gc"
  | "subcontractor"
  | "supplier"
  | "architect"
  | "owner"
  | "general";

export interface Estimate {
  id: string;
  organizationId: string;
  createdByUserId: string;
  projectId?: string;

  name: string;
  description?: string;
  estimateNumber?: string;

  jobName?: string;
  gcName?: string;
  ownerName?: string;
  address?: string;
  city?: string;
  state?: string;
  zipCode?: string;

  bidDate?: string;
  dueDate?: string;

  subtotal: number;
  markupTotal: number;
  grandTotal: number;

  overheadPercent?: number;
  profitPercent?: number;
  taxPercent?: number;

  status: EstimateStatus;
  notes?: string;

  confidenceLow?: number;
  confidenceHigh?: number;
  confidenceBasis?: string;

  createdAt: string;
  updatedAt: string;
}

export interface EstimateSection {
  id: string;
  estimateId: string;
  name: string;
  description?: string;
  sortOrder: number;

  materialTotal: number;
  laborTotal: number;
  equipmentTotal: number;
  subcontractTotal: number;
  otherTotal: number;
  sectionTotal: number;

  createdAt: string;
  updatedAt: string;
}

export interface EstimateLineItem {
  id: string;
  estimateId: string;
  sectionId?: string;
  sortOrder: number;

  code?: string;
  description: string;
  uom: string;
  quantity: number;

  materialUnitCost: number;
  materialTotal: number;
  laborUnitCost: number;
  laborTotal: number;
  laborHours: number;
  equipmentUnitCost: number;
  equipmentTotal: number;
  subcontractTotal: number;
  otherUnitCost: number;
  otherTotal: number;

  lineTotal: number;
  notes?: string;

  createdAt: string;
  updatedAt: string;
}

export interface EstimateMarkup {
  id: string;
  estimateId: string;
  markupType: MarkupType;
  description?: string;

  materialPercent: number;
  laborPercent: number;
  equipmentPercent: number;
  subPercent: number;
  otherPercent: number;

  markupAmount: number;
  sortOrder: number;

  createdAt: string;
  updatedAt: string;
}

export interface Bid {
  id: string;
  organizationId: string;
  estimateId: string;
  projectId?: string;

  bidAmount: number;
  status: BidStatus;

  submittedTo?: string;
  submittedDate?: string;
  responseDate?: string;

  wonDate?: string;
  lostReason?: string;
  competitorBid?: number;

  notes?: string;

  createdAt: string;
  updatedAt: string;
}

// ========================================
// Contacts & Companies
// ========================================

export interface Contact {
  id: string;
  organizationId: string;
  companyId?: string;
  firstName: string;
  lastName: string;
  email?: string;
  phone?: string;
  mobile?: string;
  title?: string;
  contactType: ContactType;
  notes?: string;
  createdAt: string;
  updatedAt: string;
}

export interface Company {
  id: string;
  organizationId: string;
  name: string;
  address?: string;
  city?: string;
  state?: string;
  zipCode?: string;
  phone?: string;
  email?: string;
  website?: string;
  companyType: CompanyType;
  isMBE: boolean;
  isWBE: boolean;
  isDBE: boolean;
  insuranceExpiry?: string;
  bondingCapacity?: number;
  notes?: string;
  createdAt: string;
  updatedAt: string;
}

// ========================================
// API Types - New Module Requests/Responses
// ========================================

// Project
export interface CreateProjectRequest {
  name: string;
  description?: string;
  status?: ProjectStatus;
  projectNumber?: string;
  address?: string;
  city?: string;
  state?: string;
  zipCode?: string;
  gcName?: string;
  ownerName?: string;
  architectName?: string;
  contractAmount?: number;
  retainagePercent?: number;
  startDate?: string;
  endDate?: string;
}

export interface ListProjectsResponse {
  projects: Project[];
  total: number;
}

// Estimate
export interface CreateEstimateRequest {
  name: string;
  description?: string;
  estimateNumber?: string;
  jobName?: string;
  gcName?: string;
  ownerName?: string;
  address?: string;
  city?: string;
  state?: string;
  bidDate?: string;
  dueDate?: string;
  overheadPercent?: number;
  profitPercent?: number;
  taxPercent?: number;
}

export interface CreateLineItemRequest {
  sectionId?: string;
  code?: string;
  description: string;
  uom?: string;
  quantity?: number;
  materialUnitCost?: number;
  laborUnitCost?: number;
  laborHours?: number;
  equipmentUnitCost?: number;
  subcontractTotal?: number;
  otherUnitCost?: number;
  notes?: string;
}

export interface EstimateDetailResponse {
  estimate: Estimate;
  sections: EstimateSection[];
  lineItems: EstimateLineItem[];
  markups: EstimateMarkup[];
  bid?: Bid;
}

// Daily Log
export interface CreateDailyLogRequest {
  projectId: string;
  logDate: string;
  weatherCondition?: WeatherCondition;
  tempHigh?: number;
  tempLow?: number;
  crewCount?: number;
  hoursWorked?: number;
  workPerformed?: string;
  materialsUsed?: string;
  equipmentUsed?: string;
  delayHours?: number;
  delayReason?: string;
  notes?: string;
}

// RFI
export interface CreateRFIRequest {
  projectId: string;
  subject: string;
  question: string;
  priority?: RFIPriority;
  assignedTo?: string;
  dateRequired?: string;
}

// Change Order
export interface CreateChangeOrderRequest {
  projectId: string;
  title: string;
  description: string;
  reason?: string;
  amount: number;
  markupPercent?: number;
  daysAdded?: number;
}

// Bid
export interface CreateBidRequest {
  estimateId: string;
  bidAmount: number;
  submittedTo?: string;
  notes?: string;
}
