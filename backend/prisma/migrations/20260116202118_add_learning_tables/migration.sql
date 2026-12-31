-- AlterTable
ALTER TABLE "clauses" ADD COLUMN     "changed_phrases" TEXT[],
ADD COLUMN     "edit_strategy" TEXT,
ADD COLUMN     "safe_edit_confidence" INTEGER,
ADD COLUMN     "safe_edit_rationale" TEXT,
ADD COLUMN     "safe_edit_text" TEXT,
ADD COLUMN     "stretch_edit_confidence" INTEGER,
ADD COLUMN     "stretch_edit_rationale" TEXT,
ADD COLUMN     "stretch_edit_text" TEXT;

-- CreateTable
CREATE TABLE "clause_revision_feedback" (
    "id" TEXT NOT NULL,
    "clause_id" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "analysis_id" TEXT NOT NULL,
    "revision_tier" TEXT NOT NULL,
    "action" TEXT NOT NULL,
    "modified_text" TEXT,
    "user_comment" TEXT,
    "suggested_safe" TEXT,
    "suggested_stretch" TEXT,
    "original_text" TEXT NOT NULL,
    "clause_type" TEXT,
    "sub_type" TEXT,
    "risk_score" INTEGER,
    "rule_hits" TEXT[],
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "clause_revision_feedback_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "industry_best_practices" (
    "id" TEXT NOT NULL,
    "clause_type" TEXT NOT NULL,
    "sub_type" TEXT,
    "risk_pattern" TEXT,
    "practice_type" TEXT NOT NULL,
    "search_pattern" TEXT,
    "safe_replacement" TEXT,
    "stretch_replacement" TEXT,
    "talking_points" TEXT[],
    "rationale" TEXT NOT NULL,
    "success_rate" DOUBLE PRECISION,
    "sample_size" INTEGER NOT NULL DEFAULT 0,
    "source" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'active',
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,
    "last_used_at" TIMESTAMP(3),

    CONSTRAINT "industry_best_practices_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "ai_events" (
    "id" TEXT NOT NULL,
    "organization_id" TEXT NOT NULL,
    "analysis_id" TEXT,
    "clause_id" TEXT,
    "user_id" TEXT,
    "event_type" TEXT NOT NULL,
    "event_data" JSONB NOT NULL,
    "model_used" TEXT,
    "prompt_version" TEXT,
    "latency_ms" INTEGER,
    "tokens_cost" DOUBLE PRECISION,
    "parent_event_id" TEXT,
    "correlation_id" TEXT,
    "occurred_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "ai_events_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "prompt_versions" (
    "id" TEXT NOT NULL,
    "prompt_name" TEXT NOT NULL,
    "version" TEXT NOT NULL,
    "system_prompt" TEXT NOT NULL,
    "user_template" TEXT,
    "description" TEXT,
    "changes" TEXT,
    "status" TEXT NOT NULL DEFAULT 'draft',
    "traffic_weight" INTEGER NOT NULL DEFAULT 0,
    "total_calls" INTEGER NOT NULL DEFAULT 0,
    "avg_latency_ms" DOUBLE PRECISION,
    "avg_tokens" DOUBLE PRECISION,
    "success_rate" DOUBLE PRECISION,
    "cost_per_call" DOUBLE PRECISION,
    "created_by" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "activated_at" TIMESTAMP(3),
    "deprecated_at" TIMESTAMP(3),

    CONSTRAINT "prompt_versions_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "model_metrics" (
    "id" TEXT NOT NULL,
    "date" DATE NOT NULL,
    "model" TEXT NOT NULL,
    "task_type" TEXT NOT NULL,
    "prompt_version" TEXT,
    "organization_id" TEXT,
    "call_count" INTEGER NOT NULL DEFAULT 0,
    "total_input_tokens" INTEGER NOT NULL DEFAULT 0,
    "total_output_tokens" INTEGER NOT NULL DEFAULT 0,
    "total_cost" DOUBLE PRECISION NOT NULL DEFAULT 0,
    "avg_latency_ms" DOUBLE PRECISION,
    "p50_latency_ms" DOUBLE PRECISION,
    "p95_latency_ms" DOUBLE PRECISION,
    "p99_latency_ms" DOUBLE PRECISION,
    "human_override_rate" DOUBLE PRECISION,
    "feedback_score_avg" DOUBLE PRECISION,
    "accuracy_estimate" DOUBLE PRECISION,
    "error_count" INTEGER NOT NULL DEFAULT 0,
    "timeout_count" INTEGER NOT NULL DEFAULT 0,
    "fallback_count" INTEGER NOT NULL DEFAULT 0,
    "cache_hit_count" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "model_metrics_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "training_examples" (
    "id" TEXT NOT NULL,
    "task_type" TEXT NOT NULL,
    "input_text" TEXT NOT NULL,
    "clause_type" TEXT,
    "context_data" JSONB,
    "ai_output" JSONB NOT NULL,
    "gold_output" JSONB NOT NULL,
    "quality" TEXT NOT NULL DEFAULT 'unreviewed',
    "expert_reviewed" BOOLEAN NOT NULL DEFAULT false,
    "confidence_score" DOUBLE PRECISION,
    "source_type" TEXT NOT NULL,
    "source_clause_id" TEXT,
    "source_user_id" TEXT,
    "source_org_id" TEXT,
    "used_in_training" BOOLEAN NOT NULL DEFAULT false,
    "training_run_id" TEXT,
    "used_as_few_shot" INTEGER NOT NULL DEFAULT 0,
    "tags" TEXT[],
    "notes" TEXT,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "reviewed_at" TIMESTAMP(3),
    "reviewed_by" TEXT,

    CONSTRAINT "training_examples_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "feedback_campaigns" (
    "id" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "description" TEXT,
    "target_task_type" TEXT,
    "target_clause_types" TEXT[],
    "target_orgs" TEXT[],
    "min_risk_score" INTEGER,
    "max_risk_score" INTEGER,
    "feedback_schema" JSONB NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'draft',
    "target_responses" INTEGER NOT NULL DEFAULT 100,
    "actual_responses" INTEGER NOT NULL DEFAULT 0,
    "start_at" TIMESTAMP(3),
    "end_at" TIMESTAMP(3),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "created_by" TEXT,

    CONSTRAINT "feedback_campaigns_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "feedback_campaign_responses" (
    "id" TEXT NOT NULL,
    "campaign_id" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "clause_id" TEXT,
    "analysis_id" TEXT,
    "response_data" JSONB NOT NULL,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "time_spent_ms" INTEGER,

    CONSTRAINT "feedback_campaign_responses_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "learning_jobs" (
    "id" TEXT NOT NULL,
    "job_type" TEXT NOT NULL,
    "status" TEXT NOT NULL DEFAULT 'pending',
    "input_data" JSONB,
    "output_data" JSONB,
    "error_message" TEXT,
    "scheduled_for" TIMESTAMP(3),
    "started_at" TIMESTAMP(3),
    "completed_at" TIMESTAMP(3),
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "learning_jobs_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "clause_revision_feedback_clause_id_idx" ON "clause_revision_feedback"("clause_id");

-- CreateIndex
CREATE INDEX "clause_revision_feedback_user_id_idx" ON "clause_revision_feedback"("user_id");

-- CreateIndex
CREATE INDEX "clause_revision_feedback_revision_tier_action_idx" ON "clause_revision_feedback"("revision_tier", "action");

-- CreateIndex
CREATE INDEX "clause_revision_feedback_clause_type_action_idx" ON "clause_revision_feedback"("clause_type", "action");

-- CreateIndex
CREATE INDEX "industry_best_practices_clause_type_status_idx" ON "industry_best_practices"("clause_type", "status");

-- CreateIndex
CREATE INDEX "industry_best_practices_practice_type_status_idx" ON "industry_best_practices"("practice_type", "status");

-- CreateIndex
CREATE INDEX "ai_events_organization_id_occurred_at_idx" ON "ai_events"("organization_id", "occurred_at");

-- CreateIndex
CREATE INDEX "ai_events_analysis_id_idx" ON "ai_events"("analysis_id");

-- CreateIndex
CREATE INDEX "ai_events_event_type_occurred_at_idx" ON "ai_events"("event_type", "occurred_at");

-- CreateIndex
CREATE INDEX "ai_events_correlation_id_idx" ON "ai_events"("correlation_id");

-- CreateIndex
CREATE INDEX "ai_events_parent_event_id_idx" ON "ai_events"("parent_event_id");

-- CreateIndex
CREATE INDEX "prompt_versions_prompt_name_status_idx" ON "prompt_versions"("prompt_name", "status");

-- CreateIndex
CREATE INDEX "prompt_versions_status_idx" ON "prompt_versions"("status");

-- CreateIndex
CREATE UNIQUE INDEX "prompt_versions_prompt_name_version_key" ON "prompt_versions"("prompt_name", "version");

-- CreateIndex
CREATE INDEX "model_metrics_date_idx" ON "model_metrics"("date");

-- CreateIndex
CREATE INDEX "model_metrics_model_date_idx" ON "model_metrics"("model", "date");

-- CreateIndex
CREATE INDEX "model_metrics_task_type_date_idx" ON "model_metrics"("task_type", "date");

-- CreateIndex
CREATE INDEX "model_metrics_organization_id_date_idx" ON "model_metrics"("organization_id", "date");

-- CreateIndex
CREATE UNIQUE INDEX "model_metrics_date_model_task_type_prompt_version_organizat_key" ON "model_metrics"("date", "model", "task_type", "prompt_version", "organization_id");

-- CreateIndex
CREATE INDEX "training_examples_task_type_quality_idx" ON "training_examples"("task_type", "quality");

-- CreateIndex
CREATE INDEX "training_examples_clause_type_task_type_idx" ON "training_examples"("clause_type", "task_type");

-- CreateIndex
CREATE INDEX "training_examples_quality_idx" ON "training_examples"("quality");

-- CreateIndex
CREATE INDEX "training_examples_source_org_id_idx" ON "training_examples"("source_org_id");

-- CreateIndex
CREATE INDEX "feedback_campaigns_status_idx" ON "feedback_campaigns"("status");

-- CreateIndex
CREATE INDEX "feedback_campaign_responses_campaign_id_idx" ON "feedback_campaign_responses"("campaign_id");

-- CreateIndex
CREATE INDEX "feedback_campaign_responses_user_id_idx" ON "feedback_campaign_responses"("user_id");

-- CreateIndex
CREATE INDEX "learning_jobs_job_type_status_idx" ON "learning_jobs"("job_type", "status");

-- CreateIndex
CREATE INDEX "learning_jobs_scheduled_for_idx" ON "learning_jobs"("scheduled_for");

-- AddForeignKey
ALTER TABLE "clause_revision_feedback" ADD CONSTRAINT "clause_revision_feedback_clause_id_fkey" FOREIGN KEY ("clause_id") REFERENCES "clauses"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "clause_revision_feedback" ADD CONSTRAINT "clause_revision_feedback_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "clause_revision_feedback" ADD CONSTRAINT "clause_revision_feedback_analysis_id_fkey" FOREIGN KEY ("analysis_id") REFERENCES "analyses"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "feedback_campaign_responses" ADD CONSTRAINT "feedback_campaign_responses_campaign_id_fkey" FOREIGN KEY ("campaign_id") REFERENCES "feedback_campaigns"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- RenameIndex
ALTER INDEX "analyses_contractId_status_idx" RENAME TO "analyses_contract_id_status_idx";

-- RenameIndex
ALTER INDEX "clauses_analysisId_adjustedRiskLevel_idx" RENAME TO "clauses_analysis_id_adjusted_risk_level_idx";

-- RenameIndex
ALTER INDEX "clauses_analysisId_clauseType_idx" RENAME TO "clauses_analysis_id_clause_type_idx";

-- RenameIndex
ALTER INDEX "contracts_organizationId_createdAt_idx" RENAME TO "contracts_organization_id_created_at_idx";

-- RenameIndex
ALTER INDEX "contracts_organizationId_status_idx" RENAME TO "contracts_organization_id_status_idx";
