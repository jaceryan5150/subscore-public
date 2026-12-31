defmodule Subscore.Projects.DailyLog do
  @moduledoc """
  A daily field report for a construction project.

  Records weather conditions, crew size, hours worked, work performed,
  materials and equipment used, delays, and visitor information.
  One log per project per date is the typical pattern.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @weather_conditions ~w(clear cloudy rain snow wind fog hot cold)

  schema "daily_logs" do
    field :log_date, :date
    field :weather_condition, :string
    field :temp_high, :decimal
    field :temp_low, :decimal
    field :crew_count, :integer
    field :hours_worked, :decimal
    field :work_performed, :string
    field :materials_used, :string
    field :equipment_used, :string
    field :delays, :string
    field :visitors, :string
    field :notes, :string

    belongs_to :project, Subscore.Projects.Project, foreign_key: :project_id
    belongs_to :created_by, Subscore.Accounts.User, foreign_key: :created_by_user_id

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  @create_fields [
    :log_date,
    :weather_condition,
    :temp_high,
    :temp_low,
    :crew_count,
    :hours_worked,
    :work_performed,
    :materials_used,
    :equipment_used,
    :delays,
    :visitors,
    :notes,
    :project_id,
    :created_by_user_id
  ]

  @update_fields @create_fields -- [:project_id, :created_by_user_id]

  @doc "Changeset for creating a new daily log. Requires date, project, and creator."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(daily_log, attrs) do
    daily_log
    |> cast(attrs, @create_fields)
    |> validate_required([:log_date, :project_id, :created_by_user_id])
    |> validate_inclusion(:weather_condition, @weather_conditions)
    |> validate_number(:crew_count, greater_than_or_equal_to: 0)
    |> validate_number(:hours_worked, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:project_id)
    |> foreign_key_constraint(:created_by_user_id)
    |> Subscore.Schema.maybe_put_id()
  end

  @doc "Changeset for updating an existing daily log. Cannot change project or creator."
  @spec update_changeset(t(), map()) :: Ecto.Changeset.t()
  def update_changeset(daily_log, attrs) do
    daily_log
    |> cast(attrs, @update_fields)
    |> validate_inclusion(:weather_condition, @weather_conditions)
    |> validate_number(:crew_count, greater_than_or_equal_to: 0)
    |> validate_number(:hours_worked, greater_than_or_equal_to: 0)
  end
end
