defmodule SubscoreWeb.FinanceController do
  @moduledoc """
  Aggregates financial data from Projects, Estimating, and Contracts
  for the Finance/Accounting dashboard view.

  Role-gated: only `admin` and `office_manager` roles may access.
  All queries are scoped by organization_id for multi-tenant isolation.
  """
  use SubscoreWeb, :controller

  import Ecto.Query

  alias Subscore.Repo
  alias Subscore.Accounts
  alias Subscore.Projects.{Project, ChangeOrder}
  alias Subscore.Estimating.Estimate

  @allowed_roles ~w(admin office_manager)

  @accounting_signals [
    %{
      id: "sig_fin_001",
      title: "Invoice received — Example Mechanical ($14,200)",
      source: "accounting@demoyoursolution.dev",
      timestamp: "2026-03-12T09:14:00Z",
      signal_type: "invoice",
      urgency: "high"
    },
    %{
      id: "sig_fin_002",
      title: "Lien waiver request — Cedar Ridge Clinic",
      source: "docs@demoyoursolution.dev",
      timestamp: "2026-03-12T10:32:00Z",
      signal_type: "lien_waiver",
      urgency: "medium"
    },
    %{
      id: "sig_fin_003",
      title: "Payment application #3 — Northgate Commons ($42,800)",
      source: "accounting@demoyoursolution.dev",
      timestamp: "2026-03-11T15:45:00Z",
      signal_type: "payment_app",
      urgency: "high"
    },
    %{
      id: "sig_fin_004",
      title: "Insurance certificate expiring — Example Insurance Co. (Mar 28)",
      source: "docs@demoyoursolution.dev",
      timestamp: "2026-03-10T08:20:00Z",
      signal_type: "insurance",
      urgency: "medium"
    },
    %{
      id: "sig_fin_005",
      title: "Retainage release pending — Lakewood Health ($7,260)",
      source: "accounting@demoyoursolution.dev",
      timestamp: "2026-03-11T11:05:00Z",
      signal_type: "retainage",
      urgency: "low"
    },
    %{
      id: "sig_fin_006",
      title: "Subcontractor W-9 missing — Example Electrical Co.",
      source: "docs@demoyoursolution.dev",
      timestamp: "2026-03-12T13:50:00Z",
      signal_type: "compliance",
      urgency: "high"
    }
  ]

  @doc "GET /api/finance/overview — aggregated financial dashboard data."
  @spec overview(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def overview(conn, _params) do
    with {:ok, _role} <- authorize(conn) do
      org_id = conn.assigns.organization_id

      project_summaries = build_project_summaries(org_id)
      org_totals = build_org_totals(org_id)

      json(conn, %{
        projects: project_summaries,
        totals: org_totals,
        accountingSignals: @accounting_signals,
        quickbooks: %{
          connected: false,
          provider: "quickbooks",
          message: "Connect QuickBooks to sync invoices, payments, and P&L automatically"
        }
      })
    else
      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "Forbidden — requires admin or office_manager role"})
    end
  end

  # --- Authorization ---

  @spec authorize(Plug.Conn.t()) :: {:ok, String.t()} | {:error, :forbidden}
  defp authorize(conn) do
    role = resolve_user_role(conn)

    if role in @allowed_roles do
      {:ok, role}
    else
      {:error, :forbidden}
    end
  end

  @spec resolve_user_role(Plug.Conn.t()) :: String.t()
  defp resolve_user_role(conn) do
    case Map.get(conn.assigns, :user_role) do
      nil ->
        # Auth plug may not set user_role — fall back to the user record
        user = Accounts.get_user!(conn.assigns.user_id)
        user.role || "member"

      role ->
        role
    end
  end

  # --- Project-level summaries ---

  @spec build_project_summaries(String.t()) :: [map()]
  defp build_project_summaries(org_id) do
    projects =
      Project
      |> where(organization_id: ^org_id)
      |> order_by(desc: :created_at)
      |> Repo.all()

    project_ids = Enum.map(projects, & &1.id)

    co_stats = change_order_stats_by_project(project_ids)
    estimate_totals = estimate_totals_by_project(project_ids)

    Enum.map(projects, fn project ->
      co =
        Map.get(co_stats, project.id, %{
          count: 0,
          approved: Decimal.new(0),
          pending: Decimal.new(0)
        })

      est_total = Map.get(estimate_totals, project.id)

      %{
        id: project.id,
        name: project.name,
        status: project.status,
        contractAmount: decimal_to_string(project.contract_amount),
        currentAmount: decimal_to_string(project.current_amount),
        changeOrders: %{
          count: co.count,
          approvedTotal: Decimal.to_string(co.approved),
          pendingTotal: Decimal.to_string(co.pending)
        },
        estimateGrandTotal: decimal_to_string(est_total)
      }
    end)
  end

  @spec change_order_stats_by_project([String.t()]) :: %{String.t() => map()}
  defp change_order_stats_by_project([]), do: %{}

  defp change_order_stats_by_project(project_ids) do
    rows =
      ChangeOrder
      |> where([co], co.project_id in ^project_ids)
      |> group_by([co], [co.project_id, co.status])
      |> select([co], %{
        project_id: co.project_id,
        status: co.status,
        count: count(co.id),
        total: sum(co.amount)
      })
      |> Repo.all()

    Enum.reduce(rows, %{}, fn row, acc ->
      entry =
        Map.get(acc, row.project_id, %{
          count: 0,
          approved: Decimal.new(0),
          pending: Decimal.new(0)
        })

      updated =
        case row.status do
          "approved" ->
            %{
              entry
              | count: entry.count + row.count,
                approved: Decimal.add(entry.approved, row.total || Decimal.new(0))
            }

          status when status in ~w(draft submitted) ->
            %{
              entry
              | count: entry.count + row.count,
                pending: Decimal.add(entry.pending, row.total || Decimal.new(0))
            }

          _other ->
            %{entry | count: entry.count + row.count}
        end

      Map.put(acc, row.project_id, updated)
    end)
  end

  @spec estimate_totals_by_project([String.t()]) :: %{String.t() => Decimal.t() | nil}
  defp estimate_totals_by_project([]), do: %{}

  defp estimate_totals_by_project(project_ids) do
    Estimate
    |> where([e], e.project_id in ^project_ids)
    |> where([e], not is_nil(e.grand_total))
    |> group_by([e], e.project_id)
    |> select([e], {e.project_id, sum(e.grand_total)})
    |> Repo.all()
    |> Map.new()
  end

  # --- Organization-level totals ---

  @spec build_org_totals(String.t()) :: map()
  defp build_org_totals(org_id) do
    total_contract_value =
      Project
      |> where(organization_id: ^org_id)
      |> select([p], sum(p.contract_amount))
      |> Repo.one() || Decimal.new(0)

    {approved_cos, pending_cos} = org_change_order_totals(org_id)

    estimated_backlog =
      Estimate
      |> join(:inner, [e], p in Project, on: e.project_id == p.id)
      |> where([e, p], p.organization_id == ^org_id and p.status == "bidding")
      |> where([e, _p], not is_nil(e.grand_total))
      |> select([e, _p], sum(e.grand_total))
      |> Repo.one() || Decimal.new(0)

    %{
      totalContractValue: Decimal.to_string(total_contract_value),
      totalApprovedChangeOrders: Decimal.to_string(approved_cos),
      totalPendingChangeOrders: Decimal.to_string(pending_cos),
      totalEstimatedBacklog: Decimal.to_string(estimated_backlog)
    }
  end

  @spec org_change_order_totals(String.t()) :: {Decimal.t(), Decimal.t()}
  defp org_change_order_totals(org_id) do
    rows =
      ChangeOrder
      |> join(:inner, [co], p in Project, on: co.project_id == p.id)
      |> where([_co, p], p.organization_id == ^org_id)
      |> group_by([co, _p], co.status)
      |> select([co, _p], {co.status, sum(co.amount)})
      |> Repo.all()
      |> Map.new()

    approved = Map.get(rows, "approved", nil) || Decimal.new(0)

    pending =
      Enum.reduce(~w(draft submitted), Decimal.new(0), fn status, acc ->
        Decimal.add(acc, Map.get(rows, status, nil) || Decimal.new(0))
      end)

    {approved, pending}
  end

  # --- Serialization helpers ---

  @spec decimal_to_string(Decimal.t() | nil) :: String.t() | nil
  defp decimal_to_string(nil), do: nil
  defp decimal_to_string(%Decimal{} = d), do: Decimal.to_string(d)
end
