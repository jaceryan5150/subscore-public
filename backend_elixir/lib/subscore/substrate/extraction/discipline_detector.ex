defmodule Subscore.Substrate.Extraction.DisciplineDetector do
  @moduledoc """
  Detects construction discipline from sheet number prefix or title text.

  Standard CSI discipline prefixes: A=Architectural, S=Structural,
  M=Mechanical, E=Electrical, P=Plumbing, FP=Fire Protection, C=Civil, L=Landscape.
  Values match the DrawingSheet schema's discipline enum.
  """

  @prefix_map %{
    "A" => "architectural",
    "S" => "structural",
    "M" => "mechanical",
    "E" => "electrical",
    "P" => "plumbing",
    "FP" => "fire_protection",
    "C" => "civil",
    "L" => "landscape"
  }

  @keyword_map [
    {~r/\b(ARCHITECT|FLOOR\s*PLAN|FINISH\s*PLAN|ELEVATION|CEILING\s*PLAN|DOOR\s*SCHEDULE)\b/i,
     "architectural"},
    {~r/\b(STRUCTURAL|FOUNDATION|FRAMING)\b/i, "structural"},
    {~r/\b(MECHANICAL|HVAC|DUCT|AIR\s*HANDLING)\b/i, "mechanical"},
    {~r/\b(ELECTRICAL|POWER\s*PLAN|LIGHTING|PANEL\s*SCHEDULE)\b/i, "electrical"},
    {~r/\b(PLUMBING|PIPING|RISER|DRAINAGE)\b/i, "plumbing"},
    {~r/\b(FIRE\s*PROTECTION|SPRINKLER|FIRE\s*ALARM)\b/i, "fire_protection"},
    {~r/\b(CIVIL|GRADING|SITE\s*PLAN|PAVING)\b/i, "civil"},
    {~r/\b(LANDSCAPE|PLANTING|IRRIGATION)\b/i, "landscape"}
  ]

  @doc "Detect discipline from a normalized sheet number (e.g., 'A-101'). Returns discipline string."
  @spec detect(String.t() | nil) :: String.t()
  def detect(nil), do: "other"

  def detect(sheet_number) when is_binary(sheet_number) do
    case Regex.run(~r/^([A-Z]{1,2})-/, sheet_number) do
      [_, prefix] -> Map.get(@prefix_map, prefix, "other")
      _ -> "other"
    end
  end

  @doc "Detect discipline from title text using keyword matching."
  @spec detect_from_text(String.t() | nil) :: String.t()
  def detect_from_text(nil), do: "other"
  def detect_from_text(""), do: "other"

  def detect_from_text(text) when is_binary(text) do
    @keyword_map
    |> Enum.find_value(fn {pattern, discipline} ->
      if Regex.match?(pattern, text), do: discipline
    end)
    |> Kernel.||("other")
  end
end
