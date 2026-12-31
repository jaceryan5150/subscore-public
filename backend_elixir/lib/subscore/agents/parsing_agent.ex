defmodule Subscore.Agents.ParsingAgent do
  @moduledoc """
  Phase 1 of the analysis pipeline: parse contract document into clauses.

  Pure function module (not a GenServer). Called by the Orchestrator.

  Steps:
  1. Download file from storage
  2. Extract text via PdfParser
  3. Split into clauses via ClauseSplitter
  4. Return updated state with populated clauses
  """

  alias Subscore.Storage
  alias Subscore.Parsing.{PdfParser, ClauseSplitter}

  @doc """
  Run the parsing phase. Expects state with `contract.source_file_url` populated.
  Returns `{:ok, updated_state}` or `{:error, reason, state}`.
  """
  def run(state) do
    file_key = state.contract.source_file_url

    with {:ok, content} <- Storage.download(file_key),
         tmp_path <- write_temp(content, file_key),
         {:ok, raw_text} <- PdfParser.extract_text(tmp_path),
         clauses <- ClauseSplitter.split(raw_text) do
      File.rm(tmp_path)

      updated_state =
        state
        |> put_in([:contract, :raw_text], raw_text)
        |> Map.put(:clauses, clauses)
        |> put_in([:system, :current_agent], :parsing)

      {:ok, updated_state}
    else
      {:error, reason} ->
        {:error, reason, put_in(state, [:system, :errors], [reason | state.system.errors])}
    end
  end

  defp write_temp(content, file_key) do
    ext = Path.extname(file_key)

    tmp_path =
      Path.join(System.tmp_dir!(), "subscore_parse_#{:erlang.unique_integer([:positive])}#{ext}")

    File.write!(tmp_path, content)
    tmp_path
  end
end
