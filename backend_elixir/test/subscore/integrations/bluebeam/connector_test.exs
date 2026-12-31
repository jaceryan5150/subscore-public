defmodule Subscore.Integrations.Bluebeam.ConnectorTest do
  use ExUnit.Case, async: true

  alias Subscore.Integrations.Bluebeam.Connector

  describe "provider_name/0" do
    test "returns bluebeam" do
      assert Connector.provider_name() == "bluebeam"
    end
  end

  describe "required_scopes/0" do
    test "returns studio read scope" do
      assert Connector.required_scopes() == ["studio.read"]
    end
  end

  describe "resource_types/0" do
    test "returns all Bluebeam resource types" do
      types = Connector.resource_types()
      assert "sessions" in types
      assert "markups" in types
      assert "documents" in types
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
