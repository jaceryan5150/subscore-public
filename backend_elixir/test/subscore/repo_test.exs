defmodule Subscore.RepoTest do
  use ExUnit.Case, async: true

  test "repo is configured and running" do
    assert Subscore.Repo
           |> Process.whereis()
           |> is_pid()
  end
end
