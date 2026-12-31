defmodule Subscore.Intelligence.SignalCollector do
  @moduledoc """
  Buffers behavioral signals in ETS and flushes to the database in batches.

  User interactions (clicks, views, dismissals) generate many small signals.
  Writing each one individually would create unnecessary database load. This
  GenServer absorbs signals into an ETS table and periodically flushes them
  to the database via `Intelligence.record_signals/1`.

  Flush triggers:
  - Buffer reaches threshold (50 signals)
  - Periodic timer fires (every 30 seconds)
  - Explicit `flush/0` call (used in tests and graceful shutdown)
  """

  use GenServer

  require Logger

  alias Subscore.Intelligence

  @ets_table :signal_buffer
  @flush_threshold 50
  @flush_interval_ms :timer.seconds(30)

  # --- Client API ---

  @doc "Start the SignalCollector linked to the calling process."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc "Record a behavioral signal. Buffers in ETS without blocking the caller."
  @spec record(map()) :: :ok
  def record(signal) when is_map(signal) do
    GenServer.cast(__MODULE__, {:record, signal})
  end

  @doc "Flush all buffered signals to the database. Returns the number of signals written."
  @spec flush() :: non_neg_integer()
  def flush do
    GenServer.call(__MODULE__, :flush)
  end

  @doc "Return the number of signals currently buffered in ETS."
  @spec buffer_size() :: non_neg_integer()
  def buffer_size do
    case :ets.info(@ets_table) do
      :undefined -> 0
      info -> Keyword.get(info, :size, 0)
    end
  end

  # --- Server Callbacks ---

  @impl true
  def init(_opts) do
    table = :ets.new(@ets_table, [:bag, :protected, :named_table])
    schedule_flush()
    {:ok, %{table: table}}
  end

  @impl true
  def handle_cast({:record, signal}, state) do
    :ets.insert(@ets_table, {System.monotonic_time(), signal})

    if buffer_size() >= @flush_threshold do
      do_flush()
    end

    {:noreply, state}
  end

  @impl true
  def handle_call(:flush, _from, state) do
    count = do_flush()
    {:reply, count, state}
  end

  @impl true
  def handle_info(:periodic_flush, state) do
    do_flush()
    schedule_flush()
    {:noreply, state}
  end

  # --- Private ---

  defp do_flush do
    entries = :ets.tab2list(@ets_table)
    :ets.delete_all_objects(@ets_table)

    case entries do
      [] ->
        0

      entries ->
        signals = Enum.map(entries, fn {_monotonic_time, signal} -> signal end)

        try do
          {count, _} = Intelligence.record_signals(signals)
          count
        rescue
          e ->
            Logger.error(
              "SignalCollector: flush failed, #{length(signals)} signals dropped: #{inspect(e)}"
            )

            0
        end
    end
  end

  defp schedule_flush do
    Process.send_after(self(), :periodic_flush, @flush_interval_ms)
  end
end
