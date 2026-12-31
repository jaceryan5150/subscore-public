defmodule Subscore.Intelligence do
  @moduledoc """
  The Intelligence bounded context.

  Manages desk items, proactive insights, behavioral signals, and user
  preferences. All queries are scoped by organization_id for multi-tenant
  isolation. This context provides the data layer for the Desk & Cabinet
  intelligence surface.
  """

  import Ecto.Query
  alias Subscore.Repo
  alias Subscore.Intelligence.{DeskItem, ProactiveInsight, BehavioralSignal, UserPreference}

  # --- Desk Items ---

  @doc "List active desk items for an org, ordered by urgency (highest first)."
  @spec list_desk_items(String.t(), keyword()) :: [DeskItem.t()]
  def list_desk_items(org_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 5)
    user_id = Keyword.get(opts, :user_id)

    DeskItem
    |> where([d], d.organization_id == ^org_id and d.status == "active")
    |> then(fn query ->
      if user_id do
        where(query, [d], is_nil(d.user_id) or d.user_id == ^user_id)
      else
        query
      end
    end)
    |> order_by([d], desc: d.urgency_score)
    |> limit(^limit)
    |> Repo.all()
  end

  @doc "Count active desk items for an org (for overflow indicator)."
  @spec count_active_desk_items(String.t()) :: non_neg_integer()
  def count_active_desk_items(org_id) do
    DeskItem
    |> where([d], d.organization_id == ^org_id and d.status == "active")
    |> Repo.aggregate(:count)
  end

  @doc "Create a desk item."
  @spec create_desk_item(map()) :: {:ok, DeskItem.t()} | {:error, Ecto.Changeset.t()}
  def create_desk_item(attrs) do
    %DeskItem{}
    |> DeskItem.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Dismiss a desk item."
  @spec dismiss_desk_item(String.t()) :: {:ok, DeskItem.t()} | {:error, :not_found}
  def dismiss_desk_item(id) do
    case Repo.get(DeskItem, id) do
      nil -> {:error, :not_found}
      item -> item |> DeskItem.dismiss_changeset() |> Repo.update()
    end
  end

  # --- Proactive Insights ---

  @doc "Get the latest active insight for an org (for conversation bar passive mode)."
  @spec get_latest_insight(String.t()) :: ProactiveInsight.t() | nil
  def get_latest_insight(org_id) do
    ProactiveInsight
    |> where([i], i.organization_id == ^org_id and i.status in ["active", "surfaced"])
    |> order_by([i], desc: i.inserted_at)
    |> limit(1)
    |> Repo.one()
  end

  @doc "Create a proactive insight."
  @spec create_insight(map()) :: {:ok, ProactiveInsight.t()} | {:error, Ecto.Changeset.t()}
  def create_insight(attrs) do
    %ProactiveInsight{}
    |> ProactiveInsight.create_changeset(attrs)
    |> Repo.insert()
  end

  # --- Behavioral Signals ---

  @doc "Record a batch of behavioral signals (called by SignalCollector flush)."
  @spec record_signals([map()]) :: {non_neg_integer(), nil}
  def record_signals(signals) when is_list(signals) do
    now = DateTime.utc_now()

    valid_types = BehavioralSignal.signal_types()

    entries =
      signals
      |> Enum.filter(fn signal ->
        Map.get(signal, :signal_type) in valid_types
      end)
      |> Enum.map(fn signal ->
        signal
        |> Map.put(:id, Ecto.UUID.generate())
        |> Map.put(:inserted_at, now)
        |> Map.put(:updated_at, now)
      end)

    Repo.insert_all(BehavioralSignal, entries)
  end

  # --- User Preferences ---

  @doc "Get all preferences for a user."
  @spec get_preferences(String.t()) :: [UserPreference.t()]
  def get_preferences(user_id) do
    UserPreference
    |> where([p], p.user_id == ^user_id)
    |> Repo.all()
  end

  @doc "Set a user preference (upsert by user_id + preference_key)."
  @spec set_preference(map()) :: {:ok, UserPreference.t()} | {:error, Ecto.Changeset.t()}
  def set_preference(attrs) do
    %UserPreference{}
    |> UserPreference.changeset(attrs)
    |> Repo.insert(
      on_conflict: {:replace, [:preference_value, :source, :confidence, :updated_at]},
      conflict_target: [:user_id, :preference_key]
    )
  end
end
