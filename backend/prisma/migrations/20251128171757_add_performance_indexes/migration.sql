-- Add composite indexes for improved query performance

-- Contract composite indexes
CREATE INDEX IF NOT EXISTS "contracts_organizationId_status_idx" ON "contracts"("organization_id", "status");
CREATE INDEX IF NOT EXISTS "contracts_organizationId_createdAt_idx" ON "contracts"("organization_id", "created_at");

-- Analysis composite index
CREATE INDEX IF NOT EXISTS "analyses_contractId_status_idx" ON "analyses"("contract_id", "status");

-- Clause composite indexes
CREATE INDEX IF NOT EXISTS "clauses_analysisId_adjustedRiskLevel_idx" ON "clauses"("analysis_id", "adjusted_risk_level");
CREATE INDEX IF NOT EXISTS "clauses_analysisId_clauseType_idx" ON "clauses"("analysis_id", "clause_type");
