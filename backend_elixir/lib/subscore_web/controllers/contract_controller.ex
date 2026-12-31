defmodule SubscoreWeb.ContractController do
  use SubscoreWeb, :controller

  alias Subscore.Contracts

  def index(conn, params) do
    org_id = conn.assigns.organization_id
    limit = Map.get(params, "limit", "20") |> String.to_integer()
    offset = Map.get(params, "offset", "0") |> String.to_integer()

    contracts = Contracts.list_contracts(org_id, limit: limit, offset: offset)

    json(conn, %{
      contracts: Enum.map(contracts, &contract_json/1),
      total: length(contracts)
    })
  end

  def show(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Contracts.get_contract(id) do
      %{organization_id: ^org_id} = contract ->
        json(conn, %{contract: contract_json(contract)})

      %{} ->
        conn |> put_status(:not_found) |> json(%{error: "Contract not found"})

      nil ->
        conn |> put_status(:not_found) |> json(%{error: "Contract not found"})
    end
  end

  def delete(conn, %{"id" => id}) do
    org_id = conn.assigns.organization_id

    case Contracts.get_contract(id) do
      %{organization_id: ^org_id} = contract ->
        {:ok, _} = Contracts.delete_contract(contract)
        send_resp(conn, :no_content, "")

      _ ->
        conn |> put_status(:not_found) |> json(%{error: "Contract not found"})
    end
  end

  defp contract_json(contract) do
    %{
      id: contract.id,
      title: contract.title,
      gcName: contract.gc_name,
      projectName: contract.project_name,
      status: contract.status,
      sourceFileUrl: contract.source_file_url,
      fileType: contract.file_type,
      fileSizeBytes: contract.file_size_bytes,
      uploadedByUserId: contract.uploaded_by_user_id,
      projectId: contract.project_id,
      organizationId: contract.organization_id,
      createdAt: contract.created_at,
      updatedAt: contract.updated_at
    }
  end
end
