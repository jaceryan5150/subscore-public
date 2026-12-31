defmodule SubscoreWeb.UploadControllerTest do
  use SubscoreWeb.ConnCase, async: false

  alias Subscore.Accounts
  alias Subscore.Storage.Local

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Upload Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "upload-#{System.unique_integer([:positive])}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    {:ok, token, _} = Subscore.AuthHelper.encode_and_sign(user)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")

    {:ok, conn: conn, org: org, user: user}
  end

  describe "POST /api/contracts/upload" do
    test "uploads a PDF and creates a contract", %{conn: conn} do
      fixture_path = Path.join([File.cwd!(), "test", "fixtures", "sample_contract.pdf"])

      upload = %Plug.Upload{
        path: fixture_path,
        filename: "test_contract.pdf",
        content_type: "application/pdf"
      }

      conn = post(conn, ~p"/api/contracts/upload", %{"file" => upload})
      response = json_response(conn, 201)

      assert response["contract"]["id"] != nil
      assert response["contract"]["status"] == "not_started"
      assert response["contract"]["fileType"] == "application/pdf"
      assert response["contract"]["title"] == "test contract"

      # Clean up the uploaded file
      if file_key = response["contract"]["sourceFileUrl"] do
        Local.delete(file_key)
      end
    end

    test "returns 400 when no file provided", %{conn: conn} do
      conn = post(conn, ~p"/api/contracts/upload", %{})
      assert json_response(conn, 400)["error"] == "No file provided"
    end

    test "returns 422 when file is not a PDF", %{conn: conn} do
      # Create a temporary non-PDF file
      tmp_path = Path.join(System.tmp_dir!(), "test.txt")
      File.write!(tmp_path, "not a pdf")

      upload = %Plug.Upload{
        path: tmp_path,
        filename: "test.txt",
        content_type: "text/plain"
      }

      conn = post(conn, ~p"/api/contracts/upload", %{"file" => upload})
      response = json_response(conn, 422)
      assert response["error"] == "Only PDF files are accepted"

      File.rm(tmp_path)
    end
  end
end
