defmodule Subscore.Accounts.Organization do
  use Subscore.Schema

  # Maps to existing "organizations" table created by Prisma
  schema "organizations" do
    field :name, :string
    field :industry, :string
    field :annual_revenue_band, :string, source: :annual_revenue_band

    has_many :users, Subscore.Accounts.User
    has_many :contracts, Subscore.Contracts.Contract

    timestamps(inserted_at: :created_at, updated_at: :updated_at, type: :naive_datetime)
  end

  def changeset(organization, attrs) do
    organization
    |> cast(attrs, [:name, :industry, :annual_revenue_band])
    |> validate_required([:name])
    |> Subscore.Schema.maybe_put_id()
  end
end
