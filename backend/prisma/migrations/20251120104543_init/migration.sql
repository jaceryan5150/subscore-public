-- CreateTable
CREATE TABLE "organizations" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "industry" TEXT,
    "annual_revenue_band" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "organizations_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "users" (
    "id" TEXT NOT NULL,
    "organization_id" TEXT NOT NULL,
    "email" TEXT NOT NULL,
    "hashed_password" TEXT NOT NULL,
    "role" TEXT NOT NULL DEFAULT 'member',
    "first_name" TEXT,
    "last_name" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "last_login_at" TIMESTAMP(3),

    CONSTRAINT "users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "contracts" (
    "id" TEXT NOT NULL,
    "organization_id" TEXT NOT NULL,
    "uploaded_by_user_id" TEXT NOT NULL,
    "title" TEXT NOT NULL,
    "gc_name" TEXT,
    "project_name" TEXT,
    "status" TEXT NOT NULL DEFAULT 'not_started',
    "source_file_url" TEXT NOT NULL,
    "file_type" TEXT NOT NULL,
    "file_size_bytes" INTEGER NOT NULL,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "contracts_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "analyses" (
    "id" TEXT NOT NULL,
    "contract_id" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'not_started',
    "overall_risk_score" INTEGER,
    "overall_risk_level" TEXT,
    "main_themes" TEXT[],
    "summary_text" TEXT,
    "llm_model" TEXT,
    "prompt_version" TEXT,
    "ruleset_version" TEXT,
    "escalation_level" TEXT,
    "negotiation_notes" TEXT,
    "started_at" TIMESTAMP(3),
    "completed_at" TIMESTAMP(3),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "analyses_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "clauses" (
    "id" TEXT NOT NULL,
    "analysis_id" TEXT NOT NULL,
    "index" INTEGER NOT NULL,
    "heading" TEXT,
    "text" TEXT NOT NULL,
    "page_start" INTEGER,
    "page_end" INTEGER,
    "section_id" TEXT,
    "clause_type" TEXT,
    "sub_type" TEXT,
    "llm_risk_level" TEXT,
    "llm_risk_score" INTEGER,
    "llm_explanation" TEXT,
    "rule_hits" TEXT[],
    "tags" TEXT[],
    "adjusted_risk_score" INTEGER,
    "adjusted_risk_level" TEXT,
    "suggested_revision" TEXT,
    "negotiation_points" TEXT,
    "qa_flags" TEXT[],
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "clauses_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "analysis_checkpoints" (
    "id" TEXT NOT NULL,
    "analysis_id" TEXT NOT NULL,
    "phase" TEXT NOT NULL,
    "state_snapshot" TEXT NOT NULL,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "analysis_checkpoints_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "rulesets" (
    "id" TEXT NOT NULL,
    "version" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "rules_json" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'draft',
    "created_by" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "notes" TEXT,

    CONSTRAINT "rulesets_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "clause_feedback" (
    "id" TEXT NOT NULL,
    "analysis_id" TEXT NOT NULL,
    "clause_id" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "override_risk_level" TEXT,
    "override_risk_score" INTEGER,
    "override_text" TEXT,
    "comments" TEXT,
    "labels" TEXT[],
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "clause_feedback_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ruleset_proposals" (
    "id" TEXT NOT NULL,
    "base_version" TEXT NOT NULL,
    "proposed_version" TEXT NOT NULL,
    "changes_json" TEXT NOT NULL,
    "metrics_snapshot" TEXT,
    "status" TEXT NOT NULL DEFAULT 'pending',
    "reviewed_by" TEXT,
    "reviewed_at" TIMESTAMP(3),
    "review_notes" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ruleset_proposals_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ruleset_evaluations" (
    "id" TEXT NOT NULL,
    "ruleset_version" TEXT NOT NULL,
    "baseline_version" TEXT,
    "sample_size" INTEGER NOT NULL,
    "disagreement_rate" DOUBLE PRECISION,
    "metrics_json" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "notes" TEXT,

    CONSTRAINT "ruleset_evaluations_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "users_email_key" ON "users"("email");

-- CreateIndex
CREATE INDEX "users_organization_id_idx" ON "users"("organization_id");

-- CreateIndex
CREATE INDEX "contracts_organization_id_idx" ON "contracts"("organization_id");

-- CreateIndex
CREATE INDEX "contracts_status_idx" ON "contracts"("status");

-- CreateIndex
CREATE INDEX "contracts_created_at_idx" ON "contracts"("created_at");

-- CreateIndex
CREATE INDEX "analyses_contract_id_idx" ON "analyses"("contract_id");

-- CreateIndex
CREATE INDEX "analyses_status_idx" ON "analyses"("status");

-- CreateIndex
CREATE INDEX "clauses_analysis_id_idx" ON "clauses"("analysis_id");

-- CreateIndex
CREATE INDEX "clauses_clause_type_idx" ON "clauses"("clause_type");

-- CreateIndex
CREATE INDEX "clauses_adjusted_risk_level_idx" ON "clauses"("adjusted_risk_level");

-- CreateIndex
CREATE INDEX "analysis_checkpoints_analysis_id_idx" ON "analysis_checkpoints"("analysis_id");

-- CreateIndex
CREATE INDEX "analysis_checkpoints_phase_idx" ON "analysis_checkpoints"("phase");

-- CreateIndex
CREATE UNIQUE INDEX "rulesets_version_key" ON "rulesets"("version");

-- CreateIndex
CREATE INDEX "rulesets_status_idx" ON "rulesets"("status");

-- CreateIndex
CREATE INDEX "rulesets_version_idx" ON "rulesets"("version");

-- CreateIndex
CREATE INDEX "clause_feedback_analysis_id_idx" ON "clause_feedback"("analysis_id");

-- CreateIndex
CREATE INDEX "clause_feedback_clause_id_idx" ON "clause_feedback"("clause_id");

-- CreateIndex
CREATE INDEX "clause_feedback_user_id_idx" ON "clause_feedback"("user_id");

-- CreateIndex
CREATE INDEX "ruleset_proposals_status_idx" ON "ruleset_proposals"("status");

-- CreateIndex
CREATE INDEX "ruleset_evaluations_ruleset_version_idx" ON "ruleset_evaluations"("ruleset_version");

-- AddForeignKey
ALTER TABLE "users" ADD CONSTRAINT "users_organization_id_fkey" FOREIGN KEY ("organization_id") REFERENCES "organizations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "contracts" ADD CONSTRAINT "contracts_organization_id_fkey" FOREIGN KEY ("organization_id") REFERENCES "organizations"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "contracts" ADD CONSTRAINT "contracts_uploaded_by_user_id_fkey" FOREIGN KEY ("uploaded_by_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "analyses" ADD CONSTRAINT "analyses_contract_id_fkey" FOREIGN KEY ("contract_id") REFERENCES "contracts"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "clauses" ADD CONSTRAINT "clauses_analysis_id_fkey" FOREIGN KEY ("analysis_id") REFERENCES "analyses"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "analysis_checkpoints" ADD CONSTRAINT "analysis_checkpoints_analysis_id_fkey" FOREIGN KEY ("analysis_id") REFERENCES "analyses"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "clause_feedback" ADD CONSTRAINT "clause_feedback_analysis_id_fkey" FOREIGN KEY ("analysis_id") REFERENCES "analyses"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "clause_feedback" ADD CONSTRAINT "clause_feedback_clause_id_fkey" FOREIGN KEY ("clause_id") REFERENCES "clauses"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "clause_feedback" ADD CONSTRAINT "clause_feedback_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
