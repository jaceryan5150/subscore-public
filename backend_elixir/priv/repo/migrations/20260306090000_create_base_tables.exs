defmodule Subscore.Repo.Migrations.CreateBaseTables do
  use Ecto.Migration

  def change do
    # =============================================
    # Accounts Context (Foundation)
    # =============================================

    create table(:organizations, primary_key: false) do
      add :id, :string, primary_key: true
      add :name, :string, null: false
      add :industry, :string
      add :annual_revenue_band, :string

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create table(:users, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :email, :string, null: false
      add :hashed_password, :string, null: false
      add :role, :string, null: false, default: "member"
      add :first_name, :string
      add :last_name, :string
      add :last_login_at, :naive_datetime

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create unique_index(:users, [:email])
    create index(:users, [:organization_id])

    # =============================================
    # Contracts Context (Phase 1)
    # =============================================

    create table(:contracts, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :uploaded_by_user_id, references(:users, type: :string), null: false
      add :title, :string, null: false
      add :gc_name, :string
      add :project_name, :string
      add :status, :string, null: false, default: "not_started"
      add :source_file_url, :string, null: false
      add :file_type, :string, null: false
      add :file_size_bytes, :integer, null: false
      add :project_id, :string

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:contracts, [:organization_id])

    create table(:analyses, primary_key: false) do
      add :id, :string, primary_key: true
      add :contract_id, references(:contracts, type: :string, on_delete: :delete_all), null: false
      add :status, :string, null: false, default: "not_started"
      add :overall_risk_score, :integer
      add :overall_risk_level, :string
      add :escalation_level, :string
      add :main_themes, {:array, :string}, default: []
      add :summary_text, :text
      add :negotiation_notes, :text
      add :llm_model, :string
      add :prompt_version, :string
      add :ruleset_version, :string
      add :started_at, :naive_datetime
      add :completed_at, :naive_datetime

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:analyses, [:contract_id])

    create table(:clauses, primary_key: false) do
      add :id, :string, primary_key: true
      add :analysis_id, references(:analyses, type: :string, on_delete: :delete_all), null: false
      add :index, :integer, null: false
      add :heading, :string
      add :text, :text, null: false
      add :page_start, :integer
      add :page_end, :integer
      add :section_id, :string

      # Classification
      add :clause_type, :string
      add :sub_type, :string

      # LLM risk assessment
      add :llm_risk_level, :string
      add :llm_risk_score, :integer
      add :llm_explanation, :text

      # Rules engine
      add :rule_hits, {:array, :string}, default: []
      add :tags, {:array, :string}, default: []
      add :adjusted_risk_score, :integer
      add :adjusted_risk_level, :string

      # Negotiation
      add :suggested_revision, :text
      add :negotiation_points, :text

      # Two-tier edits
      add :safe_edit_text, :text
      add :safe_edit_rationale, :text
      add :safe_edit_confidence, :integer
      add :stretch_edit_text, :text
      add :stretch_edit_rationale, :text
      add :stretch_edit_confidence, :integer
      add :edit_strategy, :string
      add :changed_phrases, {:array, :string}, default: []

      # QA
      add :qa_flags, {:array, :string}, default: []

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:clauses, [:analysis_id])

    create table(:analysis_checkpoints, primary_key: false) do
      add :id, :string, primary_key: true
      add :analysis_id, references(:analyses, type: :string, on_delete: :delete_all), null: false
      add :phase, :string, null: false
      add :state_snapshot, :text, null: false

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:analysis_checkpoints, [:analysis_id])
  end
end
