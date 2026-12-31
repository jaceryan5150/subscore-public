defmodule SubscoreWeb.EstimateController do
  @moduledoc """
  REST controller for estimates with multi-tenant isolation.

  All actions scope data by the authenticated user's organization_id,
  which is injected by the OrgScope plug. Estimates belonging to other
  organizations are invisible and return 404.
  """
  use SubscoreWeb, :controller

  alias Subscore.Estimating
  alias Subscore.Estimating.Bid
  alias Subscore.Repo

  require Logger

  import SubscoreWeb.ErrorHelpers

  @doc "List estimates for the authenticated organization."
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, params) do
    org_id = conn.assigns.organization_id
    limit = Map.get(params, "limit", "20") |> String.to_integer()
    offset = Map.get(params, "offset", "0") |> String.to_integer()
    status = Map.get(params, "status")

    estimates =
      Estimating.list_estimates(org_id, limit: limit, offset: offset, status: status)

    json(conn, %{
      estimates: Enum.map(estimates, &estimate_json/1),
      total: length(estimates)
    })
  end

  @doc "Show a single estimate with sections, line items, and bid."
  @spec show(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def show(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(id) do
      %{organization_id: ^org_id} = estimate ->
        estimate = Repo.preload(estimate, [:sections, :line_items, :bid])
        json(conn, %{estimate: estimate_detail_json(estimate)})

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Create a new estimate scoped to the authenticated organization."
  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, %{"estimate" => estimate_params}) do
    org_id = conn.assigns.organization_id
    user_id = conn.assigns.user_id

    attrs =
      estimate_params
      |> Map.put("organization_id", org_id)
      |> Map.put("created_by_user_id", user_id)

    case Estimating.create_estimate(attrs) do
      {:ok, estimate} ->
        conn
        |> put_status(:created)
        |> json(%{estimate: estimate_json(estimate)})

      {:error, changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: format_errors(changeset)})
    end
  end

  @doc "Update an existing estimate. Returns 404 for missing or cross-org estimates."
  @spec update(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def update(conn, %{"id" => id, "estimate" => estimate_params}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(id) do
      %{organization_id: ^org_id} = estimate ->
        case Estimating.update_estimate(estimate, estimate_params) do
          {:ok, updated} ->
            json(conn, %{estimate: estimate_json(updated)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Delete an estimate. Returns 204 on success, 404 if not found or cross-org."
  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(id) do
      %{organization_id: ^org_id} = estimate ->
        {:ok, _} = Estimating.delete_estimate(estimate)
        send_resp(conn, :no_content, "")

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Add a line item to an estimate. Returns 404 if the parent estimate is not found."
  @spec add_line_item(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def add_line_item(conn, %{"estimate_id" => estimate_id, "line_item" => line_item_params}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(estimate_id) do
      %{organization_id: ^org_id} ->
        case Estimating.add_line_item(estimate_id, line_item_params) do
          {:ok, line_item} ->
            conn
            |> put_status(:created)
            |> json(%{line_item: line_item_json(line_item)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Update an existing line item. Returns 404 if the parent estimate is not found or cross-org."
  @spec update_line_item(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def update_line_item(conn, %{
        "estimate_id" => estimate_id,
        "line_item_id" => line_item_id,
        "line_item" => line_item_params
      }) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(estimate_id) do
      %{organization_id: ^org_id} ->
        case Estimating.get_line_item(line_item_id) do
          %{estimate_id: ^estimate_id} = line_item ->
            case Estimating.update_line_item(line_item, line_item_params) do
              {:ok, updated} ->
                json(conn, %{line_item: line_item_json(updated)})

              {:error, changeset} ->
                conn
                |> put_status(:unprocessable_entity)
                |> json(%{error: format_errors(changeset)})
            end

          _ ->
            conn |> put_status(:not_found) |> json(%{error: "Line item not found"})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Delete a line item. Returns 204 on success, 404 if not found or cross-org."
  @spec delete_line_item(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete_line_item(conn, %{"estimate_id" => estimate_id, "line_item_id" => line_item_id}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(estimate_id) do
      %{organization_id: ^org_id} ->
        case Estimating.get_line_item(line_item_id) do
          %{estimate_id: ^estimate_id} = line_item ->
            {:ok, _} = Estimating.remove_line_item(line_item)
            send_resp(conn, :no_content, "")

          _ ->
            conn |> put_status(:not_found) |> json(%{error: "Line item not found"})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Create a new section within an estimate. Returns 404 if the parent estimate is not found."
  @spec create_section(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create_section(conn, %{"estimate_id" => estimate_id, "section" => section_params}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(estimate_id) do
      %{organization_id: ^org_id} ->
        case Estimating.create_section(estimate_id, section_params) do
          {:ok, section} ->
            conn
            |> put_status(:created)
            |> json(%{section: section_json(section)})

          {:error, changeset} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: format_errors(changeset)})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Delete a section. Returns 204 on success, 404 if not found or cross-org."
  @spec delete_section(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete_section(conn, %{"estimate_id" => estimate_id, "section_id" => section_id}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(estimate_id) do
      %{organization_id: ^org_id} ->
        case Estimating.get_section(section_id) do
          %{estimate_id: ^estimate_id} = section ->
            {:ok, _} = Estimating.delete_section(section)
            send_resp(conn, :no_content, "")

          _ ->
            conn |> put_status(:not_found) |> json(%{error: "Section not found"})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Recalculate section and estimate totals atomically."
  @spec recalculate(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def recalculate(conn, %{"estimate_id" => estimate_id}) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(estimate_id) do
      %{organization_id: ^org_id} ->
        case Estimating.recalculate_totals(estimate_id) do
          {:ok, updated_estimate} ->
            json(conn, %{estimate: estimate_json(updated_estimate)})

          {:error, reason} ->
            Logger.error("Estimate recalculation failed for #{estimate_id}: #{inspect(reason)}")

            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: "Failed to recalculate estimate totals"})
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "Generate a bid from the estimate's current grand total."
  @spec generate_bid(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def generate_bid(conn, %{"estimate_id" => estimate_id} = params) do
    org_id = conn.assigns.organization_id

    case Estimating.get_estimate(estimate_id) do
      %{organization_id: ^org_id} = estimate ->
        # get_estimate/1 does not preload associations — must preload :bid explicitly
        estimate = Repo.preload(estimate, :bid)

        # Reject if estimate has never been recalculated — a $0 bid is not a safe default
        if is_nil(estimate.grand_total) do
          conn
          |> put_status(:unprocessable_entity)
          |> json(%{
            error: "Estimate has no calculated total. Run recalculate before generating a bid."
          })
        else
          case estimate.bid do
            nil ->
              bid_attrs = %{
                estimate_id: estimate.id,
                organization_id: org_id,
                bid_amount: estimate.grand_total,
                status: "pending",
                notes: get_in(params, ["bid", "notes"])
              }

              case Estimating.create_bid(bid_attrs) do
                {:ok, bid} ->
                  conn
                  |> put_status(:created)
                  |> json(%{bid: bid_json(bid)})

                {:error, changeset} ->
                  conn
                  |> put_status(:unprocessable_entity)
                  |> json(%{error: format_errors(changeset)})
              end

            %Bid{} ->
              conn
              |> put_status(:unprocessable_entity)
              |> json(%{error: "Estimate already has a bid"})
          end
        end

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Estimate not found"})
    end
  end

  @doc "List unit cost library entries for the organization, with optional search filter."
  @spec list_unit_costs(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def list_unit_costs(conn, params) do
    org_id = conn.assigns.organization_id

    # Optional search filter
    entries =
      case Map.get(params, "q") do
        nil -> Estimating.list_unit_costs(org_id)
        "" -> Estimating.list_unit_costs(org_id)
        query -> Estimating.search_unit_costs(org_id, query)
      end

    json(conn, %{
      unit_costs:
        Enum.map(entries, fn e ->
          %{
            id: e.id,
            code: e.code,
            description: e.description,
            uom: e.uom,
            category: e.category,
            materialUnitCost: e.material_unit_cost && Decimal.to_float(e.material_unit_cost),
            laborUnitCost: e.labor_unit_cost && Decimal.to_float(e.labor_unit_cost),
            laborHoursPerUnit: e.labor_hours_per_unit && Decimal.to_float(e.labor_hours_per_unit),
            equipmentUnitCost: e.equipment_unit_cost && Decimal.to_float(e.equipment_unit_cost),
            sampleCount: e.sample_count,
            source: e.source
          }
        end)
    })
  end

  # --- JSON serializers ---

  defp estimate_json(estimate) do
    %{
      id: estimate.id,
      name: estimate.name,
      description: estimate.description,
      estimateNumber: estimate.estimate_number,
      jobName: estimate.job_name,
      gcName: estimate.gc_name,
      status: estimate.status,
      subtotal: decimal_to_float(estimate.subtotal),
      markupTotal: decimal_to_float(estimate.markup_total),
      grandTotal: decimal_to_float(estimate.grand_total),
      bidDate: estimate.bid_date,
      dueDate: estimate.due_date,
      projectId: estimate.project_id,
      organizationId: estimate.organization_id,
      createdAt: estimate.created_at
    }
  end

  defp estimate_detail_json(estimate) do
    estimate_json(estimate)
    |> Map.merge(%{
      ownerName: estimate.owner_name,
      address: estimate.address,
      city: estimate.city,
      state: estimate.state,
      overheadPercent: decimal_to_float(estimate.overhead_percent),
      profitPercent: decimal_to_float(estimate.profit_percent),
      taxPercent: decimal_to_float(estimate.tax_percent),
      notes: estimate.notes,
      confidenceLow: estimate.confidence_low,
      confidenceHigh: estimate.confidence_high,
      confidenceBasis: estimate.confidence_basis,
      sections: Enum.map(estimate.sections, &section_json/1),
      lineItems: Enum.map(estimate.line_items, &line_item_json/1),
      bid: bid_json(estimate.bid)
    })
  end

  defp section_json(section) do
    %{
      id: section.id,
      name: section.name,
      description: section.description,
      sortOrder: section.sort_order,
      materialTotal: decimal_to_float(section.material_total),
      laborTotal: decimal_to_float(section.labor_total),
      equipmentTotal: decimal_to_float(section.equipment_total),
      subcontractTotal: decimal_to_float(section.subcontract_total),
      otherTotal: decimal_to_float(section.other_total),
      sectionTotal: decimal_to_float(section.section_total)
    }
  end

  defp line_item_json(line_item) do
    %{
      id: line_item.id,
      code: line_item.code,
      description: line_item.description,
      uom: line_item.uom,
      quantity: decimal_to_float(line_item.quantity),
      materialUnitCost: decimal_to_float(line_item.material_unit_cost),
      materialTotal: decimal_to_float(line_item.material_total),
      laborUnitCost: decimal_to_float(line_item.labor_unit_cost),
      laborTotal: decimal_to_float(line_item.labor_total),
      laborHours: decimal_to_float(line_item.labor_hours),
      equipmentUnitCost: decimal_to_float(line_item.equipment_unit_cost),
      equipmentTotal: decimal_to_float(line_item.equipment_total),
      subcontractTotal: decimal_to_float(line_item.subcontract_total),
      otherUnitCost: decimal_to_float(line_item.other_unit_cost),
      otherTotal: decimal_to_float(line_item.other_total),
      lineTotal: decimal_to_float(line_item.line_total),
      sortOrder: line_item.sort_order,
      notes: line_item.notes,
      sectionId: line_item.section_id,
      estimateId: line_item.estimate_id
    }
  end

  defp bid_json(nil), do: nil

  defp bid_json(bid) do
    %{
      id: bid.id,
      estimateId: bid.estimate_id,
      bidAmount: decimal_to_float(bid.bid_amount),
      status: bid.status,
      submittedTo: bid.submitted_to,
      submittedDate: bid.submitted_date,
      responseDate: bid.response_date,
      notes: bid.notes
    }
  end

  # Converts Ecto Decimal fields to floats for JSON serialization.
  # The frontend expects numeric values for arithmetic, but Jason
  # encodes %Decimal{} structs as strings by default.
  defp decimal_to_float(nil), do: 0.0
  defp decimal_to_float(%Decimal{} = d), do: Decimal.to_float(d)
  defp decimal_to_float(n) when is_number(n), do: n / 1
end
