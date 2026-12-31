defmodule Subscore.Substrate.Extraction.SheetParser do
  @moduledoc """
  Extracts and normalizes sheet numbers from drawing text and filenames.

  Construction drawings use a standard numbering convention:
  [Discipline Prefix]-[Series][Sheet Number], e.g., A-101, S-201, E-501.

  Normalizes all variants to canonical hyphenated form: "A-910" not "A910".
  """

  # Match: 1-2 letter discipline prefix + optional hyphen/dot + 3-4 digits + optional letter suffix
  @sheet_patterns [
    ~r/\b([A-Z]{1,2})-(\d{3,4}[A-Z]?)\b/,
    ~r/\b([A-Z]{1,2})(\d{3,4}[A-Z]?)\b/,
    ~r/\bSHEET\s+([A-Z]{1,2})-?(\d{3,4}[A-Z]?)\b/i,
    ~r/\bDWG\.?\s*(?:NO\.?\s*)?([A-Z]{1,2})-?(\d{3,4}[A-Z]?)\b/i
  ]

  # Known discipline prefixes for validation
  @discipline_prefixes ~w(A S M E P FP C L T G)

  @doc "Extract and normalize a sheet number from text. Returns {:ok, normalized} or :error."
  @spec parse_sheet_number(String.t() | nil) :: {:ok, String.t()} | :error
  def parse_sheet_number(nil), do: :error
  def parse_sheet_number(""), do: :error

  def parse_sheet_number(text) when is_binary(text) do
    @sheet_patterns
    |> Enum.find_value(fn pattern ->
      case Regex.run(pattern, text) do
        [_full, prefix, number] ->
          prefix = String.upcase(prefix)
          if prefix in @discipline_prefixes, do: {:ok, "#{prefix}-#{number}"}, else: nil

        _ ->
          nil
      end
    end)
    |> case do
      {:ok, _} = result -> result
      nil -> :error
    end
  end

  @doc "Extract sheet number from a filename (strips path and extension first)."
  @spec parse_from_filename(String.t() | nil) :: {:ok, String.t()} | :error
  def parse_from_filename(nil), do: :error

  def parse_from_filename(path) when is_binary(path) do
    path |> Path.basename() |> Path.rootname() |> parse_sheet_number()
  end
end
