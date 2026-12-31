defmodule Subscore.Substrate.ConflictDetector do
  @moduledoc """
  Detects conflicts in a drawing index: revision mismatches, missing sheets in sequence.

  Operates on in-memory lists of drawing sheet maps (no DB access).
  Called by the Substrate context after loading sheets from the database.
  """

  @type conflict ::
          %{type: :revision_mismatch, sheet_number: String.t(), revisions: [String.t()]}
          | %{type: :missing_in_sequence, discipline: String.t(), missing_sheets: [String.t()]}

  @doc "Detect conflicts in a list of drawing sheet maps."
  @spec detect([map()]) :: [conflict()]
  def detect([]), do: []
  def detect([_single]), do: []

  def detect(sheets) when is_list(sheets) do
    revision_conflicts = detect_revision_mismatches(sheets)
    sequence_gaps = detect_sequence_gaps(sheets)
    revision_conflicts ++ sequence_gaps
  end

  defp detect_revision_mismatches(sheets) do
    sheets
    |> Enum.group_by(& &1.sheet_number)
    |> Enum.filter(fn {_sn, group} -> length(group) > 1 end)
    |> Enum.map(fn {sheet_number, group} ->
      revisions = group |> Enum.map(& &1.revision) |> Enum.uniq() |> Enum.sort()
      %{type: :revision_mismatch, sheet_number: sheet_number, revisions: revisions}
    end)
    |> Enum.filter(fn c -> length(c.revisions) > 1 end)
  end

  defp detect_sequence_gaps(sheets) do
    sheets
    |> Enum.group_by(& &1.discipline)
    |> Enum.flat_map(fn {discipline, group} ->
      numbers =
        group
        |> Enum.map(& &1.sheet_number)
        |> Enum.uniq()
        |> Enum.map(&parse_sequence_number/1)
        |> Enum.reject(&is_nil/1)
        |> Enum.sort()

      case numbers do
        [] ->
          []

        [_single] ->
          []

        sorted ->
          {prefix, _} = hd(sorted)
          nums = Enum.map(sorted, &elem(&1, 1))
          min_n = Enum.min(nums)
          max_n = Enum.max(nums)
          expected = MapSet.new(min_n..max_n)
          actual = MapSet.new(nums)
          missing = MapSet.difference(expected, actual)

          if MapSet.size(missing) > 0 do
            missing_sheets =
              missing
              |> MapSet.to_list()
              |> Enum.sort()
              |> Enum.map(&"#{prefix}-#{&1}")

            [
              %{
                type: :missing_in_sequence,
                discipline: discipline,
                missing_sheets: missing_sheets
              }
            ]
          else
            []
          end
      end
    end)
  end

  defp parse_sequence_number(sheet_number) do
    case Regex.run(~r/^([A-Z]{1,2})-(\d+)/, sheet_number) do
      [_, prefix, num_str] ->
        case Integer.parse(num_str) do
          {num, ""} -> {prefix, num}
          _ -> nil
        end

      _ ->
        nil
    end
  end
end
