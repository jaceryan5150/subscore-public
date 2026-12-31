defmodule Subscore.Repo.Migrations.AlignColumnTypes do
  use Ecto.Migration

  @moduledoc """
  Aligns DB column types with Ecto schema definitions.
  Tables were originally created from Prisma (TypeScript backend) using float/double precision.
  Ecto schemas use :decimal which maps to PostgreSQL numeric, not double precision.
  Also adds columns that exist in Ecto schemas but were missing from the Prisma-created tables.
  """

  def change do
    # --- estimates: add missing columns ---
    alter table(:estimates) do
      add_if_not_exists :confidence_low, :numeric
      add_if_not_exists :confidence_high, :numeric
      add_if_not_exists :confidence_basis, :string
    end

    # --- estimates: float → numeric ---
    execute(
      "ALTER TABLE estimates ALTER COLUMN subtotal TYPE numeric USING subtotal::numeric",
      "ALTER TABLE estimates ALTER COLUMN subtotal TYPE double precision USING subtotal::double precision"
    )

    execute(
      "ALTER TABLE estimates ALTER COLUMN markup_total TYPE numeric USING markup_total::numeric",
      "ALTER TABLE estimates ALTER COLUMN markup_total TYPE double precision USING markup_total::double precision"
    )

    execute(
      "ALTER TABLE estimates ALTER COLUMN grand_total TYPE numeric USING grand_total::numeric",
      "ALTER TABLE estimates ALTER COLUMN grand_total TYPE double precision USING grand_total::double precision"
    )

    execute(
      "ALTER TABLE estimates ALTER COLUMN overhead_percent TYPE numeric USING overhead_percent::numeric",
      "ALTER TABLE estimates ALTER COLUMN overhead_percent TYPE double precision USING overhead_percent::double precision"
    )

    execute(
      "ALTER TABLE estimates ALTER COLUMN profit_percent TYPE numeric USING profit_percent::numeric",
      "ALTER TABLE estimates ALTER COLUMN profit_percent TYPE double precision USING profit_percent::double precision"
    )

    execute(
      "ALTER TABLE estimates ALTER COLUMN tax_percent TYPE numeric USING tax_percent::numeric",
      "ALTER TABLE estimates ALTER COLUMN tax_percent TYPE double precision USING tax_percent::double precision"
    )

    # --- estimate_line_items: float → numeric ---
    for col <- ~w(quantity material_unit_cost material_total labor_unit_cost labor_total
                   labor_hours equipment_unit_cost equipment_total subcontract_total
                   other_unit_cost other_total line_total) do
      execute(
        "ALTER TABLE estimate_line_items ALTER COLUMN #{col} TYPE numeric USING #{col}::numeric",
        "ALTER TABLE estimate_line_items ALTER COLUMN #{col} TYPE double precision USING #{col}::double precision"
      )
    end

    # --- estimate_sections: float → numeric ---
    for col <-
          ~w(material_total labor_total equipment_total subcontract_total other_total section_total) do
      execute(
        "ALTER TABLE estimate_sections ALTER COLUMN #{col} TYPE numeric USING #{col}::numeric",
        "ALTER TABLE estimate_sections ALTER COLUMN #{col} TYPE double precision USING #{col}::double precision"
      )
    end

    # --- bids: float → numeric ---
    for col <- ~w(bid_amount competitor_bid) do
      execute(
        "ALTER TABLE bids ALTER COLUMN #{col} TYPE numeric USING #{col}::numeric",
        "ALTER TABLE bids ALTER COLUMN #{col} TYPE double precision USING #{col}::double precision"
      )
    end

    # --- unit_cost_library: create if missing, then float → numeric ---
    # This table may not exist if Prisma never created it
    execute(
      """
      CREATE TABLE IF NOT EXISTS unit_cost_library (
        id text PRIMARY KEY,
        organization_id text NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
        code text,
        description text NOT NULL,
        uom text NOT NULL DEFAULT 'EA',
        category text,
        material_unit_cost numeric NOT NULL DEFAULT 0,
        labor_unit_cost numeric NOT NULL DEFAULT 0,
        labor_hours_per_unit numeric NOT NULL DEFAULT 0,
        equipment_unit_cost numeric NOT NULL DEFAULT 0,
        sample_count integer NOT NULL DEFAULT 0,
        source text DEFAULT 'manual',
        created_at timestamp without time zone NOT NULL DEFAULT NOW(),
        updated_at timestamp without time zone NOT NULL DEFAULT NOW()
      )
      """,
      "SELECT 1"
    )

    execute(
      "CREATE INDEX IF NOT EXISTS unit_cost_library_organization_id_index ON unit_cost_library (organization_id)",
      "SELECT 1"
    )

    execute(
      "CREATE INDEX IF NOT EXISTS unit_cost_library_organization_id_category_index ON unit_cost_library (organization_id, category)",
      "SELECT 1"
    )

    # If the table already existed with float columns, convert them
    for col <- ~w(material_unit_cost labor_unit_cost labor_hours_per_unit equipment_unit_cost) do
      execute(
        "DO $$ BEGIN ALTER TABLE unit_cost_library ALTER COLUMN #{col} TYPE numeric USING #{col}::numeric; EXCEPTION WHEN others THEN NULL; END $$",
        "SELECT 1"
      )
    end

    # --- projects: float → numeric ---
    for col <- ~w(contract_amount current_amount) do
      execute(
        "ALTER TABLE projects ALTER COLUMN #{col} TYPE numeric USING #{col}::numeric",
        "ALTER TABLE projects ALTER COLUMN #{col} TYPE double precision USING #{col}::double precision"
      )
    end

    # --- change_orders: float → numeric ---
    for col <- ~w(amount markup_percent) do
      execute(
        "ALTER TABLE change_orders ALTER COLUMN #{col} TYPE numeric USING #{col}::numeric",
        "ALTER TABLE change_orders ALTER COLUMN #{col} TYPE double precision USING #{col}::double precision"
      )
    end

    # --- daily_logs: fix type mismatches ---
    # Schema expects :decimal for temp_high, temp_low, hours_worked
    # DB has integer for temps, double precision for hours_worked
    execute(
      "ALTER TABLE daily_logs ALTER COLUMN temp_high TYPE numeric USING temp_high::numeric",
      "ALTER TABLE daily_logs ALTER COLUMN temp_high TYPE integer USING temp_high::integer"
    )

    execute(
      "ALTER TABLE daily_logs ALTER COLUMN temp_low TYPE numeric USING temp_low::numeric",
      "ALTER TABLE daily_logs ALTER COLUMN temp_low TYPE integer USING temp_low::integer"
    )

    execute(
      "ALTER TABLE daily_logs ALTER COLUMN hours_worked TYPE numeric USING hours_worked::numeric",
      "ALTER TABLE daily_logs ALTER COLUMN hours_worked TYPE double precision USING hours_worked::double precision"
    )

    # --- daily_logs: add/rename columns to match Ecto schema ---
    # DB has: delay_hours, delay_reason, safety_incidents, photo_urls, status
    # Schema expects: delays, visitors (already exists), notes (already exists)
    # Add 'delays' column if it doesn't exist
    execute(
      "ALTER TABLE daily_logs ADD COLUMN IF NOT EXISTS delays text",
      "ALTER TABLE daily_logs DROP COLUMN IF EXISTS delays"
    )
  end
end
