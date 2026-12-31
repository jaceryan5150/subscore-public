defmodule Subscore.Intelligence.InsightEngine do
  @moduledoc """
  Periodic insight generation engine.

  Runs registered generators on configurable schedules, scanning all
  organizations for patterns, deadlines, and anomalies. Each generator
  produces ProactiveInsight records that surface in the conversation bar.

  Generators can also be triggered manually via `run_generator/2` for
  testing or on-demand insight generation.
  """

  use GenServer

  require Logger

  alias Subscore.Intelligence.Generators.{DeadlineGenerator, RiskPatternGenerator}

  @generators [
    %{name: :deadline, module: DeadlineGenerator, interval_ms: :timer.hours(1)},
    %{name: :risk_pattern, module: RiskPatternGenerator, interval_ms: :timer.hours(24)}
  ]

  # --- Client API ---

  @doc "Start the InsightEngine linked to the calling process."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "Manually run a specific generator for a given organization."
  @spec run_generator(atom(), String.t()) :: {:ok, list()} | {:error, :unknown_generator}
  def run_generator(generator_name, org_id) do
    case find_generator(generator_name) do
      nil ->
        {:error, :unknown_generator}

      generator ->
        generator.module.run(org_id)
    end
  end

  @doc "List available generators with their names and intervals."
  @spec list_generators() :: [%{name: atom(), module: module(), interval_ms: non_neg_integer()}]
  def list_generators do
    @generators
  end

  # --- Server Callbacks ---

  @initial_delay_ms :timer.seconds(30)

  @impl true
  def init(_opts) do
    if Application.get_env(:subscore, :insight_engine_schedule, true) do
      Enum.each(@generators, fn generator ->
        schedule_run(generator.name, @initial_delay_ms)
      end)
    end

    {:ok, %{}}
  end

  @impl true
  def handle_info({:run, generator_name}, state) do
    generator = find_generator(generator_name)

    if generator do
      try do
        run_for_all_orgs(generator)
      rescue
        e ->
          Logger.error("InsightEngine: #{generator.name} failed: #{inspect(e)}")
      end

      schedule_run(generator.name, generator.interval_ms)
    end

    {:noreply, state}
  end

  # --- Private ---

  defp find_generator(name) do
    Enum.find(@generators, fn g -> g.name == name end)
  end

  defp schedule_run(generator_name, interval_ms) do
    Process.send_after(self(), {:run, generator_name}, interval_ms)
  end

  defp run_for_all_orgs(generator) do
    org_ids = Subscore.Accounts.list_organization_ids()

    Enum.each(org_ids, fn org_id ->
      try do
        generator.module.run(org_id)
      rescue
        e ->
          Logger.error("InsightEngine: #{generator.name} failed for org #{org_id}: #{inspect(e)}")
      end
    end)
  end
end
