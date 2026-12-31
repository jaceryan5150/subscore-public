defmodule Subscore.Substrate.ConflictDetectorTest do
  use ExUnit.Case, async: true

  alias Subscore.Substrate.ConflictDetector

  describe "detect/1" do
    test "detects revision mismatch (same sheet, different revisions)" do
      sheets = [
        %{sheet_number: "A-101", revision: "1", discipline: "architectural"},
        %{sheet_number: "A-101", revision: "2", discipline: "architectural"},
        %{sheet_number: "A-102", revision: "1", discipline: "architectural"}
      ]

      conflicts = ConflictDetector.detect(sheets)

      assert length(conflicts) == 1
      [conflict] = conflicts
      assert conflict.type == :revision_mismatch
      assert conflict.sheet_number == "A-101"
      assert conflict.revisions == ["1", "2"]
    end

    test "detects missing sheets in sequence" do
      sheets = [
        %{sheet_number: "A-101", revision: "1", discipline: "architectural"},
        %{sheet_number: "A-103", revision: "1", discipline: "architectural"}
      ]

      conflicts = ConflictDetector.detect(sheets)
      missing = Enum.find(conflicts, &(&1.type == :missing_in_sequence))

      assert missing != nil
      assert "A-102" in missing.missing_sheets
    end

    test "returns empty list when no conflicts" do
      sheets = [
        %{sheet_number: "A-101", revision: "1", discipline: "architectural"},
        %{sheet_number: "A-102", revision: "1", discipline: "architectural"}
      ]

      assert ConflictDetector.detect(sheets) == []
    end

    test "returns empty for empty input" do
      assert ConflictDetector.detect([]) == []
    end

    test "handles single sheet (no conflicts possible)" do
      sheets = [%{sheet_number: "A-101", revision: "1", discipline: "architectural"}]
      assert ConflictDetector.detect(sheets) == []
    end
  end
end
