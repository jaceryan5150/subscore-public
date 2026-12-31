defmodule Subscore.Repo.Migrations.AlignProjectsSchema do
  use Ecto.Migration

  @moduledoc """
  Aligns Projects-context DB tables with Ecto schema definitions.
  The Prisma-created tables have different column names and missing columns/tables.
  """

  def change do
    # --- projects: add missing columns ---
    execute(
      "ALTER TABLE projects ADD COLUMN IF NOT EXISTS estimated_end_date date",
      "ALTER TABLE projects DROP COLUMN IF EXISTS estimated_end_date"
    )

    execute(
      "ALTER TABLE projects ADD COLUMN IF NOT EXISTS actual_end_date date",
      "ALTER TABLE projects DROP COLUMN IF EXISTS actual_end_date"
    )

    # Fix start_date: timestamp → date
    execute(
      "ALTER TABLE projects ALTER COLUMN start_date TYPE date USING start_date::date",
      "ALTER TABLE projects ALTER COLUMN start_date TYPE timestamp without time zone USING start_date::timestamp"
    )

    # --- project_members: create table ---
    execute(
      """
      CREATE TABLE IF NOT EXISTS project_members (
        id text PRIMARY KEY,
        project_id text NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
        user_id text NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        role text NOT NULL DEFAULT 'member',
        created_at timestamp without time zone NOT NULL DEFAULT NOW(),
        updated_at timestamp without time zone NOT NULL DEFAULT NOW()
      )
      """,
      "DROP TABLE IF EXISTS project_members"
    )

    execute(
      "CREATE INDEX IF NOT EXISTS project_members_project_id_index ON project_members (project_id)",
      "SELECT 1"
    )

    execute(
      "CREATE UNIQUE INDEX IF NOT EXISTS project_members_project_id_user_id_index ON project_members (project_id, user_id)",
      "SELECT 1"
    )

    # --- change_orders: add missing columns ---
    execute(
      "ALTER TABLE change_orders ADD COLUMN IF NOT EXISTS contract_id text REFERENCES contracts(id)",
      "ALTER TABLE change_orders DROP COLUMN IF EXISTS contract_id"
    )

    execute(
      "ALTER TABLE change_orders ADD COLUMN IF NOT EXISTS impact_analysis jsonb",
      "ALTER TABLE change_orders DROP COLUMN IF EXISTS impact_analysis"
    )

    execute(
      "ALTER TABLE change_orders ADD COLUMN IF NOT EXISTS approved_at timestamp without time zone",
      "ALTER TABLE change_orders DROP COLUMN IF EXISTS approved_at"
    )

    # --- rfis: add missing columns ---
    execute(
      "ALTER TABLE rfis ADD COLUMN IF NOT EXISTS date_answered timestamp without time zone",
      "ALTER TABLE rfis DROP COLUMN IF EXISTS date_answered"
    )

    execute(
      "ALTER TABLE rfis ADD COLUMN IF NOT EXISTS suggested_response text",
      "ALTER TABLE rfis DROP COLUMN IF EXISTS suggested_response"
    )
  end
end
