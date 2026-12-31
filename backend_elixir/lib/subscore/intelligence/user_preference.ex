defmodule Subscore.Intelligence.UserPreference do
  @moduledoc """
  A computed or manually-set user preference.

  Preferences drive desk personalization: which urgency signals matter
  most, default detail panel view, project card ordering. Source is either
  "system" (computed from signals) or "manual" (user override in settings).
  """
  use Subscore.Schema

  @type t :: %__MODULE__{}

  @sources ~w(system manual)

  schema "user_preferences" do
    field :preference_key, :string
    field :preference_value, :map, default: %{}
    field :source, :string, default: "system"
    field :confidence, :float

    belongs_to :organization, Subscore.Accounts.Organization
    belongs_to :user, Subscore.Accounts.User

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Changeset for setting a user preference."
  @spec changeset(t() | Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def changeset(pref, attrs) do
    pref
    |> cast(attrs, [
      :organization_id,
      :user_id,
      :preference_key,
      :preference_value,
      :source,
      :confidence
    ])
    |> validate_required([:organization_id, :user_id, :preference_key])
    |> validate_inclusion(:source, @sources)
    |> validate_number(:confidence, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 1.0)
    |> foreign_key_constraint(:organization_id)
    |> foreign_key_constraint(:user_id)
    |> unique_constraint([:user_id, :preference_key])
    |> Subscore.Schema.maybe_put_id()
  end
end
