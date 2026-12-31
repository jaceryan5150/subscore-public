defmodule Subscore.Estimating do
  @moduledoc """
  The Estimating bounded context.

  Manages estimates, sections, line items, bids, and the unit cost library.
  All queries are scoped by organization_id for multi-tenant isolation.
  """
  import Ecto.Query

  alias Ecto.Multi
  alias Subscore.Repo

  alias Subscore.Estimating.{
    Estimate,
    EstimateSection,
    EstimateLineItem,
    Bid,
    UnitCostEntry
  }

  # --- Estimates ---

  @doc "List estimates for an organization, ordered by most recent first."
  @spec list_estimates(String.t(), keyword()) :: [Estimate.t()]
  def list_estimates(org_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 20)
    offset = Keyword.get(opts, :offset, 0)
    status = Keyword.get(opts, :status)

    Estimate
    |> where(organization_id: ^org_id)
    |> maybe_filter_status(status)
    |> order_by(desc: :created_at)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  @doc "Fetch a single estimate with sections, line items, and bid preloaded."
  @spec get_estimate!(String.t()) :: Estimate.t()
  def get_estimate!(id) do
    Estimate
    |> Repo.get!(id)
    |> Repo.preload([:sections, :line_items, :bid])
  end

  @doc "Fetch a single estimate without preloads. Returns nil if not found."
  @spec get_estimate(String.t()) :: Estimate.t() | nil
  def get_estimate(id), do: Repo.get(Estimate, id)

  @doc "Create a new estimate."
  @spec create_estimate(map()) :: {:ok, Estimate.t()} | {:error, Ecto.Changeset.t()}
  def create_estimate(attrs) do
    %Estimate{}
    |> Estimate.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Update an existing estimate."
  @spec update_estimate(Estimate.t(), map()) :: {:ok, Estimate.t()} | {:error, Ecto.Changeset.t()}
  def update_estimate(%Estimate{} = estimate, attrs) do
    estimate
    |> Estimate.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Delete an estimate."
  @spec delete_estimate(Estimate.t()) :: {:ok, Estimate.t()} | {:error, Ecto.Changeset.t()}
  def delete_estimate(%Estimate{} = estimate) do
    Repo.delete(estimate)
  end

  # --- Line Items ---

  @doc "Fetch a single line item by ID. Returns nil if not found."
  @spec get_line_item(String.t()) :: EstimateLineItem.t() | nil
  def get_line_item(id), do: Repo.get(EstimateLineItem, id)

  @doc "Add a line item to an estimate."
  @spec add_line_item(String.t(), map()) ::
          {:ok, EstimateLineItem.t()} | {:error, Ecto.Changeset.t()}
  def add_line_item(estimate_id, attrs) do
    attrs = Map.put(attrs, "estimate_id", estimate_id)

    %EstimateLineItem{}
    |> EstimateLineItem.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Update an existing line item."
  @spec update_line_item(EstimateLineItem.t(), map()) ::
          {:ok, EstimateLineItem.t()} | {:error, Ecto.Changeset.t()}
  def update_line_item(%EstimateLineItem{} = line_item, attrs) do
    line_item
    |> EstimateLineItem.update_changeset(attrs)
    |> Repo.update()
  end

  @doc "Remove a line item."
  @spec remove_line_item(EstimateLineItem.t()) ::
          {:ok, EstimateLineItem.t()} | {:error, Ecto.Changeset.t()}
  def remove_line_item(%EstimateLineItem{} = line_item) do
    Repo.delete(line_item)
  end

  # --- Sections ---

  @doc "Fetch a single section by ID. Returns nil if not found."
  @spec get_section(String.t()) :: EstimateSection.t() | nil
  def get_section(id), do: Repo.get(EstimateSection, id)

  @doc "Create a new section within an estimate."
  @spec create_section(String.t(), map()) ::
          {:ok, EstimateSection.t()} | {:error, Ecto.Changeset.t()}
  def create_section(estimate_id, attrs) do
    attrs = Map.put(attrs, "estimate_id", estimate_id)

    %EstimateSection{}
    |> EstimateSection.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Delete a section."
  @spec delete_section(EstimateSection.t()) ::
          {:ok, EstimateSection.t()} | {:error, Ecto.Changeset.t()}
  def delete_section(%EstimateSection{} = section) do
    Repo.delete(section)
  end

  # --- Recalculate Totals ---

  @doc """
  Recalculate section totals from line items, then estimate totals from sections.

  Uses Ecto.Multi for atomic consistency across tables.
  """
  @spec recalculate_totals(String.t()) :: {:ok, Estimate.t()} | {:error, term()}
  def recalculate_totals(estimate_id) do
    Multi.new()
    |> Multi.run(:sections, fn _repo, _changes ->
      sections =
        EstimateSection
        |> where(estimate_id: ^estimate_id)
        |> Repo.all()

      Enum.each(sections, fn section ->
        totals = line_item_totals_for_section(section.id)

        section
        |> EstimateSection.update_changeset(totals)
        |> Repo.update!()
      end)

      {:ok, sections}
    end)
    |> Multi.run(:estimate, fn _repo, _changes ->
      estimate = Repo.get!(Estimate, estimate_id)

      section_sum =
        EstimateSection
        |> where(estimate_id: ^estimate_id)
        |> select([s], sum(s.section_total))
        |> Repo.one() || Decimal.new(0)

      subtotal = section_sum || Decimal.new(0)

      overhead = estimate.overhead_percent || Decimal.new(0)
      profit = estimate.profit_percent || Decimal.new(0)
      tax = estimate.tax_percent || Decimal.new(0)

      markup_total =
        subtotal
        |> Decimal.mult(Decimal.add(Decimal.add(overhead, profit), tax))
        |> Decimal.div(Decimal.new(100))

      grand_total = Decimal.add(subtotal, markup_total)

      estimate
      |> Estimate.update_changeset(%{
        subtotal: subtotal,
        markup_total: markup_total,
        grand_total: grand_total
      })
      |> Repo.update()
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{estimate: estimate}} -> {:ok, estimate}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  defp line_item_totals_for_section(section_id) do
    result =
      EstimateLineItem
      |> where(section_id: ^section_id)
      |> select([li], %{
        material_total: sum(li.material_total),
        labor_total: sum(li.labor_total),
        equipment_total: sum(li.equipment_total),
        subcontract_total: sum(li.subcontract_total),
        other_total: sum(li.other_total)
      })
      |> Repo.one()

    zero = Decimal.new(0)
    mat = result.material_total || zero
    lab = result.labor_total || zero
    equip = result.equipment_total || zero
    sub = result.subcontract_total || zero
    other = result.other_total || zero

    section_total =
      mat
      |> Decimal.add(lab)
      |> Decimal.add(equip)
      |> Decimal.add(sub)
      |> Decimal.add(other)

    %{
      material_total: mat,
      labor_total: lab,
      equipment_total: equip,
      subcontract_total: sub,
      other_total: other,
      section_total: section_total
    }
  end

  # --- Bids ---

  @doc "Create a new bid."
  @spec create_bid(map()) :: {:ok, Bid.t()} | {:error, Ecto.Changeset.t()}
  def create_bid(attrs) do
    %Bid{}
    |> Bid.create_changeset(attrs)
    |> Repo.insert()
  end

  # --- Unit Cost Library ---

  @doc "List unit cost entries for an organization, ordered by code."
  @spec list_unit_costs(String.t()) :: [UnitCostEntry.t()]
  def list_unit_costs(org_id) do
    UnitCostEntry
    |> where(organization_id: ^org_id)
    |> order_by(:code)
    |> Repo.all()
  end

  @doc "Fetch a single unit cost entry."
  @spec get_unit_cost!(String.t()) :: UnitCostEntry.t()
  def get_unit_cost!(id), do: Repo.get!(UnitCostEntry, id)

  @doc "Create a new unit cost entry."
  @spec create_unit_cost(map()) :: {:ok, UnitCostEntry.t()} | {:error, Ecto.Changeset.t()}
  def create_unit_cost(attrs) do
    %UnitCostEntry{}
    |> UnitCostEntry.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Search unit cost entries by code or description (case-insensitive ILIKE)."
  @spec search_unit_costs(String.t(), String.t()) :: [UnitCostEntry.t()]
  def search_unit_costs(org_id, query) do
    search = "%#{query}%"

    UnitCostEntry
    |> where(organization_id: ^org_id)
    |> where([e], ilike(e.description, ^search) or ilike(e.code, ^search))
    |> order_by(:code)
    |> Repo.all()
  end

  # --- Helpers ---

  defp maybe_filter_status(query, nil), do: query
  defp maybe_filter_status(query, status), do: where(query, status: ^status)
end
