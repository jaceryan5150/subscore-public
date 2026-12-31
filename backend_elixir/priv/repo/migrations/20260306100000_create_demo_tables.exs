defmodule Subscore.Repo.Migrations.CreateDemoTables do
  use Ecto.Migration

  def change do
    # =============================================
    # Projects Context
    # =============================================

    create table(:projects, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :name, :string, null: false
      add :description, :text
      add :status, :string, null: false, default: "bidding"
      add :project_number, :string
      add :address, :string
      add :city, :string
      add :state, :string
      add :zip_code, :string

      # Key parties
      add :gc_name, :string
      add :owner_name, :string
      add :architect_name, :string

      # Financials
      add :contract_amount, :float
      add :current_amount, :float

      # Dates
      add :start_date, :date
      add :estimated_end_date, :date
      add :actual_end_date, :date

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:projects, [:organization_id])
    create index(:projects, [:organization_id, :status])

    create table(:project_members, primary_key: false) do
      add :id, :string, primary_key: true
      add :project_id, references(:projects, type: :string, on_delete: :delete_all), null: false
      add :user_id, references(:users, type: :string, on_delete: :delete_all), null: false
      add :role, :string, null: false, default: "member"

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:project_members, [:project_id])
    create unique_index(:project_members, [:project_id, :user_id])

    create table(:project_documents, primary_key: false) do
      add :id, :string, primary_key: true
      add :project_id, references(:projects, type: :string, on_delete: :delete_all), null: false
      add :uploaded_by_user_id, references(:users, type: :string), null: false
      add :file_name, :string, null: false
      add :file_url, :string, null: false
      add :file_type, :string, null: false
      add :file_size_bytes, :integer, null: false
      add :category, :string, null: false, default: "general"
      add :description, :text

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:project_documents, [:project_id])
    create index(:project_documents, [:project_id, :category])

    create table(:daily_logs, primary_key: false) do
      add :id, :string, primary_key: true
      add :project_id, references(:projects, type: :string, on_delete: :delete_all), null: false
      add :created_by_user_id, references(:users, type: :string), null: false
      add :log_date, :date, null: false

      # Weather
      add :weather_condition, :string
      add :temp_high, :integer
      add :temp_low, :integer

      # Crew
      add :crew_count, :integer
      add :hours_worked, :float

      # Work
      add :work_performed, :text
      add :materials_used, :text
      add :equipment_used, :text

      # Delays
      add :delays, :text
      add :visitors, :text
      add :notes, :text

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:daily_logs, [:project_id])
    create index(:daily_logs, [:project_id, :log_date])

    create table(:change_orders, primary_key: false) do
      add :id, :string, primary_key: true
      add :project_id, references(:projects, type: :string, on_delete: :delete_all), null: false
      add :contract_id, references(:contracts, type: :string), null: true
      add :created_by_user_id, references(:users, type: :string), null: false
      add :co_number, :integer, null: false

      add :title, :string, null: false
      add :description, :text, null: false
      add :reason, :text
      add :status, :string, null: false, default: "draft"

      # Financial impact
      add :amount, :float, null: false, default: 0
      add :markup_percent, :float

      # Schedule impact
      add :days_added, :integer

      # AI analysis
      add :impact_analysis, :map

      # Approval
      add :approved_by, :string
      add :approved_at, :naive_datetime

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:change_orders, [:project_id])
    create unique_index(:change_orders, [:project_id, :co_number])

    create table(:rfis, primary_key: false) do
      add :id, :string, primary_key: true
      add :project_id, references(:projects, type: :string, on_delete: :delete_all), null: false
      add :created_by_user_id, references(:users, type: :string), null: false
      add :rfi_number, :integer, null: false

      add :subject, :string, null: false
      add :question, :text, null: false
      add :answer, :text

      add :status, :string, null: false, default: "open"
      add :priority, :string, null: false, default: "normal"

      add :assigned_to, :string
      add :responded_by, :string

      add :date_sent, :naive_datetime
      add :date_required, :naive_datetime
      add :date_answered, :naive_datetime

      # AI suggestion
      add :suggested_response, :text

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:rfis, [:project_id])
    create unique_index(:rfis, [:project_id, :rfi_number])

    # =============================================
    # Estimating Context
    # =============================================

    create table(:estimates, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :created_by_user_id, references(:users, type: :string), null: false
      add :project_id, references(:projects, type: :string), null: true

      add :name, :string, null: false
      add :description, :text
      add :estimate_number, :string

      # Job info
      add :job_name, :string
      add :gc_name, :string
      add :owner_name, :string
      add :address, :string
      add :city, :string
      add :state, :string

      # Dates
      add :bid_date, :naive_datetime
      add :due_date, :naive_datetime

      # Totals
      add :subtotal, :float, null: false, default: 0
      add :markup_total, :float, null: false, default: 0
      add :grand_total, :float, null: false, default: 0

      # Markup defaults
      add :overhead_percent, :float
      add :profit_percent, :float
      add :tax_percent, :float

      add :status, :string, null: false, default: "draft"
      add :notes, :text

      # AI confidence
      add :confidence_low, :float
      add :confidence_high, :float
      add :confidence_basis, :string

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:estimates, [:organization_id])
    create index(:estimates, [:organization_id, :status])

    create table(:estimate_sections, primary_key: false) do
      add :id, :string, primary_key: true
      add :estimate_id, references(:estimates, type: :string, on_delete: :delete_all), null: false

      add :name, :string, null: false
      add :description, :string
      add :sort_order, :integer, null: false, default: 0

      # Section totals
      add :material_total, :float, null: false, default: 0
      add :labor_total, :float, null: false, default: 0
      add :equipment_total, :float, null: false, default: 0
      add :subcontract_total, :float, null: false, default: 0
      add :other_total, :float, null: false, default: 0
      add :section_total, :float, null: false, default: 0

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:estimate_sections, [:estimate_id])

    create table(:estimate_line_items, primary_key: false) do
      add :id, :string, primary_key: true
      add :estimate_id, references(:estimates, type: :string, on_delete: :delete_all), null: false
      add :section_id, references(:estimate_sections, type: :string, on_delete: :nilify_all)
      add :sort_order, :integer, null: false, default: 0

      add :code, :string
      add :description, :string, null: false
      add :uom, :string, null: false, default: "EA"
      add :quantity, :float, null: false, default: 0

      # Cost categories
      add :material_unit_cost, :float, null: false, default: 0
      add :material_total, :float, null: false, default: 0
      add :labor_unit_cost, :float, null: false, default: 0
      add :labor_total, :float, null: false, default: 0
      add :labor_hours, :float, null: false, default: 0
      add :equipment_unit_cost, :float, null: false, default: 0
      add :equipment_total, :float, null: false, default: 0
      add :subcontract_total, :float, null: false, default: 0
      add :other_unit_cost, :float, null: false, default: 0
      add :other_total, :float, null: false, default: 0
      add :line_total, :float, null: false, default: 0

      add :notes, :text

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:estimate_line_items, [:estimate_id])
    create index(:estimate_line_items, [:section_id])

    create table(:bids, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :estimate_id, references(:estimates, type: :string, on_delete: :delete_all), null: false
      add :project_id, references(:projects, type: :string), null: true

      add :bid_amount, :float, null: false
      add :status, :string, null: false, default: "pending"

      add :submitted_to, :string
      add :submitted_date, :naive_datetime
      add :response_date, :naive_datetime

      add :won_date, :naive_datetime
      add :lost_reason, :string
      add :competitor_bid, :float

      add :notes, :text

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create unique_index(:bids, [:estimate_id])
    create index(:bids, [:organization_id])
    create index(:bids, [:organization_id, :status])

    create table(:unit_cost_library, primary_key: false) do
      add :id, :string, primary_key: true

      add :organization_id, references(:organizations, type: :string, on_delete: :delete_all),
        null: false

      add :code, :string
      add :description, :string, null: false
      add :uom, :string, null: false, default: "EA"
      add :category, :string

      add :material_unit_cost, :float, null: false, default: 0
      add :labor_unit_cost, :float, null: false, default: 0
      add :labor_hours_per_unit, :float, null: false, default: 0
      add :equipment_unit_cost, :float, null: false, default: 0

      add :sample_count, :integer, null: false, default: 0
      add :source, :string, default: "manual"

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:unit_cost_library, [:organization_id])
    create index(:unit_cost_library, [:organization_id, :category])

    # =============================================
    # Substrate Context
    # =============================================

    create table(:substrate_events, primary_key: false) do
      add :id, :string, primary_key: true
      add :organization_id, references(:organizations, type: :string), null: false
      add :type, :string, null: false
      add :source, :string, null: false
      add :entity_type, :string, null: false
      add :entity_id, :string, null: false
      add :actor_id, :string
      add :data, :map, null: false, default: %{}
      add :correlation_id, :string

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:substrate_events, [:organization_id, :created_at])
    create index(:substrate_events, [:organization_id, :type])
    create index(:substrate_events, [:entity_type, :entity_id])

    create table(:drawing_index, primary_key: false) do
      add :id, :string, primary_key: true
      add :project_id, references(:projects, type: :string, on_delete: :delete_all), null: false

      add :document_id, references(:project_documents, type: :string, on_delete: :delete_all),
        null: true

      add :organization_id, references(:organizations, type: :string), null: false

      add :sheet_number, :string, null: false
      add :revision, :string
      add :discipline, :string
      add :title, :string
      add :issue_status, :string
      add :page_number, :integer

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:drawing_index, [:project_id])
    create index(:drawing_index, [:project_id, :sheet_number])
    create unique_index(:drawing_index, [:project_id, :sheet_number, :revision])

    # =============================================
    # Signing Context
    # =============================================

    create table(:signing_requests, primary_key: false) do
      add :id, :string, primary_key: true
      add :contract_id, references(:contracts, type: :string, on_delete: :delete_all), null: false
      add :organization_id, references(:organizations, type: :string), null: false
      add :created_by_user_id, references(:users, type: :string), null: false

      add :documenso_document_id, :string
      add :status, :string, null: false, default: "draft"
      add :signers, :map, null: false, default: fragment("'[]'::jsonb")

      add :sent_at, :naive_datetime
      add :completed_at, :naive_datetime

      add :created_at, :naive_datetime, null: false, default: fragment("NOW()")
      add :updated_at, :naive_datetime, null: false, default: fragment("NOW()")
    end

    create index(:signing_requests, [:contract_id])
    create index(:signing_requests, [:organization_id])

    # =============================================
    # Add project_id FK to contracts (link contracts to projects)
    # =============================================
    # Note: contracts.project_id column already exists as :string field
    # but may not have a foreign key constraint. Add it if needed.
  end
end
