defmodule Subscore.Integrations.QuickBooks.ConnectorTest do
  use ExUnit.Case, async: true

  alias Subscore.Integrations.QuickBooks.Connector

  describe "provider_name/0" do
    test "returns quickbooks" do
      assert Connector.provider_name() == "quickbooks"
    end
  end

  describe "required_scopes/0" do
    test "returns QuickBooks accounting scope" do
      assert Connector.required_scopes() == ["com.intuit.quickbooks.accounting"]
    end
  end

  describe "resource_types/0" do
    test "returns all QuickBooks resource types" do
      types = Connector.resource_types()
      assert "invoices" in types
      assert "payments" in types
      assert "estimates" in types
      assert "customers" in types
      assert "vendors" in types
    end
  end

  describe "full_sync/2" do
    test "returns error for unknown resource type" do
      assert {:error, {:unknown_resource_type, "unknown"}} =
               Connector.full_sync(%{}, "unknown")
    end
  end

  describe "incremental_sync/2" do
    test "returns error for unknown resource type" do
      assert {:error, {:unknown_resource_type, "unknown"}} =
               Connector.incremental_sync(%{}, %{resource_type: "unknown"})
    end
  end
end
