defmodule Subscore.Substrate.DocumentTest do
  use Subscore.DataCase, async: true

  alias Subscore.Substrate
  alias Subscore.Substrate.Document

  @valid_attrs %{
    organization_id: nil,
    uploaded_by_user_id: nil,
    original_filename: "test_contract.pdf",
    file_type: "application/pdf",
    file_size_bytes: 2048,
    storage_key: "/uploads/org123/test_contract.pdf",
    document_type: "contract"
  }

  setup do
    {:ok, org} = Subscore.Accounts.create_organization(%{name: "Doc Test Org"})

    {:ok, user} =
      Subscore.Accounts.create_user(%{
        email: "doc-test-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  describe "create_document/1" do
    test "creates a document with valid attrs", %{org: org, user: user} do
      attrs = %{@valid_attrs | organization_id: org.id, uploaded_by_user_id: user.id}
      assert {:ok, %Document{} = doc} = Substrate.create_document(attrs)
      assert doc.original_filename == "test_contract.pdf"
      assert doc.document_type == "contract"
      assert doc.classification_confidence == nil
      assert doc.status == "uploaded"
    end

    test "fails without required fields" do
      assert {:error, changeset} = Substrate.create_document(%{})
      assert "can't be blank" in errors_on(changeset).organization_id
      assert "can't be blank" in errors_on(changeset).original_filename
      assert "can't be blank" in errors_on(changeset).storage_key
    end

    test "validates document_type enum", %{org: org, user: user} do
      attrs = %{
        @valid_attrs
        | organization_id: org.id,
          uploaded_by_user_id: user.id,
          document_type: "invalid"
      }

      assert {:error, changeset} = Substrate.create_document(attrs)
      assert "is invalid" in errors_on(changeset).document_type
    end
  end

  describe "get_document/1" do
    test "returns a document by id", %{org: org, user: user} do
      attrs = %{@valid_attrs | organization_id: org.id, uploaded_by_user_id: user.id}
      {:ok, doc} = Substrate.create_document(attrs)
      assert Substrate.get_document(doc.id) == doc
    end

    test "returns nil for non-existent id" do
      assert Substrate.get_document("non-existent-id") == nil
    end
  end

  describe "list_documents/2" do
    test "returns documents scoped by org", %{org: org, user: user} do
      attrs = %{@valid_attrs | organization_id: org.id, uploaded_by_user_id: user.id}
      {:ok, _doc} = Substrate.create_document(attrs)

      docs = Substrate.list_documents(org.id)
      assert length(docs) == 1
    end

    test "does not return documents from other orgs", %{org: org, user: user} do
      attrs = %{@valid_attrs | organization_id: org.id, uploaded_by_user_id: user.id}
      {:ok, _doc} = Substrate.create_document(attrs)

      {:ok, other_org} = Subscore.Accounts.create_organization(%{name: "Other Org"})
      assert Substrate.list_documents(other_org.id) == []
    end
  end
end
