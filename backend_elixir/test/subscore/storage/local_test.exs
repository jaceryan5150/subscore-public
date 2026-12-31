defmodule Subscore.Storage.LocalTest do
  use ExUnit.Case, async: true

  alias Subscore.Storage.Local

  @org_id "test-org-#{:erlang.unique_integer([:positive])}"

  setup do
    on_exit(fn ->
      # Clean up test uploads
      upload_dir = Path.join([Application.app_dir(:subscore), "priv/uploads", @org_id])
      File.rm_rf(upload_dir)
    end)

    :ok
  end

  test "upload/3 stores file and returns key" do
    {:ok, key} = Local.upload(@org_id, "contract.pdf", "fake pdf content")
    assert String.starts_with?(key, "#{@org_id}/")
    assert String.ends_with?(key, ".pdf")
    assert Local.exists?(key)
  end

  test "download/1 returns file contents" do
    content = "test file content here"
    {:ok, key} = Local.upload(@org_id, "test.pdf", content)
    assert {:ok, ^content} = Local.download(key)
  end

  test "delete/1 removes stored file" do
    {:ok, key} = Local.upload(@org_id, "delete-me.pdf", "content")
    assert Local.exists?(key)
    assert :ok = Local.delete(key)
    refute Local.exists?(key)
  end

  test "download/1 returns error for missing file" do
    assert {:error, :enoent} = Local.download("nonexistent/file.pdf")
  end
end
