defmodule Subscore.Substrate.Extraction.IssueStatusParserTest do
  use ExUnit.Case, async: true

  alias Subscore.Substrate.Extraction.IssueStatusParser

  describe "parse/1" do
    test "detects FOR CONSTRUCTION" do
      assert IssueStatusParser.parse("ISSUED FOR CONSTRUCTION") == {:ok, "for_construction"}
      assert IssueStatusParser.parse("FOR CONSTRUCTION") == {:ok, "for_construction"}
      assert IssueStatusParser.parse("IFC") == {:ok, "for_construction"}
    end

    test "detects FOR REVIEW" do
      assert IssueStatusParser.parse("FOR REVIEW") == {:ok, "for_review"}
      assert IssueStatusParser.parse("ISSUED FOR REVIEW") == {:ok, "for_review"}
      assert IssueStatusParser.parse("IFR") == {:ok, "for_review"}
    end

    test "detects PRELIMINARY" do
      assert IssueStatusParser.parse("PRELIMINARY") == {:ok, "preliminary"}
      assert IssueStatusParser.parse("NOT FOR CONSTRUCTION") == {:ok, "preliminary"}
    end

    test "detects AS-BUILT" do
      assert IssueStatusParser.parse("AS-BUILT") == {:ok, "as_built"}
      assert IssueStatusParser.parse("AS BUILT") == {:ok, "as_built"}
      assert IssueStatusParser.parse("RECORD DRAWINGS") == {:ok, "as_built"}
    end

    test "detects RECORD" do
      assert IssueStatusParser.parse("RECORD SET") == {:ok, "record"}
    end

    test "returns error when no status found" do
      assert IssueStatusParser.parse("no status here") == :error
      assert IssueStatusParser.parse("") == :error
      assert IssueStatusParser.parse(nil) == :error
    end
  end
end
