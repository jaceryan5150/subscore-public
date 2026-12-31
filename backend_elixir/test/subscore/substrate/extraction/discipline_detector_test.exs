defmodule Subscore.Substrate.Extraction.DisciplineDetectorTest do
  use ExUnit.Case, async: true

  alias Subscore.Substrate.Extraction.DisciplineDetector

  describe "detect/1" do
    test "detects architectural from A prefix" do
      assert DisciplineDetector.detect("A-101") == "architectural"
      assert DisciplineDetector.detect("A-910") == "architectural"
    end

    test "detects structural from S prefix" do
      assert DisciplineDetector.detect("S-201") == "structural"
    end

    test "detects mechanical from M prefix" do
      assert DisciplineDetector.detect("M-301") == "mechanical"
    end

    test "detects electrical from E prefix" do
      assert DisciplineDetector.detect("E-501") == "electrical"
    end

    test "detects plumbing from P prefix" do
      assert DisciplineDetector.detect("P-401") == "plumbing"
    end

    test "detects fire protection from FP prefix" do
      assert DisciplineDetector.detect("FP-101") == "fire_protection"
    end

    test "detects civil from C prefix" do
      assert DisciplineDetector.detect("C-101") == "civil"
    end

    test "detects landscape from L prefix" do
      assert DisciplineDetector.detect("L-101") == "landscape"
    end

    test "detects technology from T prefix" do
      assert DisciplineDetector.detect("T-101") == "other"
    end

    test "detects general from G prefix" do
      assert DisciplineDetector.detect("G-001") == "other"
    end

    test "returns other for unknown prefix" do
      assert DisciplineDetector.detect("X-101") == "other"
      assert DisciplineDetector.detect("unknown") == "other"
      assert DisciplineDetector.detect(nil) == "other"
    end
  end

  describe "detect_from_text/1" do
    test "detects discipline from text containing keywords" do
      assert DisciplineDetector.detect_from_text("ELECTRICAL POWER PLAN") == "electrical"
      assert DisciplineDetector.detect_from_text("STRUCTURAL FOUNDATION") == "structural"
      assert DisciplineDetector.detect_from_text("FLOOR PLAN") == "architectural"
      assert DisciplineDetector.detect_from_text("PLUMBING RISER") == "plumbing"
      assert DisciplineDetector.detect_from_text("HVAC LAYOUT") == "mechanical"
    end

    test "returns other when no keywords match" do
      assert DisciplineDetector.detect_from_text("GENERAL NOTES") == "other"
      assert DisciplineDetector.detect_from_text("") == "other"
    end
  end
end
