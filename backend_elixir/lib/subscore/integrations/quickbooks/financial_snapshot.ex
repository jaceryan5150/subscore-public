defmodule Subscore.Integrations.QuickBooks.FinancialSnapshot do
  @moduledoc """
  Daily financial snapshot aggregated from QuickBooks data.

  Stores point-in-time financial metrics per organization:
  revenue, AR aging, payment velocity, open invoices, margins.
  Unique on (organization_id, snapshot_date, period_type) to prevent
  duplicate rollups.
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @period_types ~w(daily weekly monthly)

  @create_fields [
    :organization_id,
    :snapshot_date,
    :period_type,
    :metrics
  ]

  schema "financial_snapshots" do
    field :snapshot_date, :date
    field :period_type, :string, default: "daily"
    field :metrics, :map, default: %{}

    belongs_to :organization, Subscore.Accounts.Organization

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for creating a financial snapshot."
  @spec create_changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def create_changeset(snapshot, attrs) do
    snapshot
    |> cast(attrs, @create_fields)
    |> validate_required([:organization_id, :snapshot_date, :metrics])
    |> validate_inclusion(:period_type, @period_types)
    |> foreign_key_constraint(:organization_id)
    |> unique_constraint([:organization_id, :snapshot_date, :period_type])
    |> Subscore.Schema.maybe_put_id()
  end
end
