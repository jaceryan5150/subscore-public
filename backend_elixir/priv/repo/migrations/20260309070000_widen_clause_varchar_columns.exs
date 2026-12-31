defmodule Subscore.Repo.Migrations.WidenClauseVarcharColumns do
  use Ecto.Migration

  @doc """
  Widen clause columns that can receive LLM-generated content.

  The changed_phrases array elements and several other fields were
  varchar(255), but LLM responses can exceed that limit.
  """
  def change do
    alter table(:clauses) do
      # LLM-generated values can exceed 255 chars
      modify :heading, :text, from: :string
      modify :clause_type, :text, from: :string
      modify :sub_type, :text, from: :string
      modify :edit_strategy, :text, from: :string
    end

    # changed_phrases array elements: varchar(255)[] → text[]
    execute(
      "ALTER TABLE clauses ALTER COLUMN changed_phrases TYPE text[] USING changed_phrases::text[]",
      "ALTER TABLE clauses ALTER COLUMN changed_phrases TYPE varchar(255)[] USING changed_phrases::varchar(255)[]"
    )
  end
end
