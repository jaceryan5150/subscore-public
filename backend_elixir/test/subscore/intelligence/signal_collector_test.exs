defmodule Subscore.Intelligence.SignalCollectorTest do
  use Subscore.DataCase, async: false

  alias Subscore.Accounts
  alias Subscore.Intelligence.SignalCollector

  setup do
    # Allow the GenServer process to use our sandbox connection
    Ecto.Adapters.SQL.Sandbox.allow(
      Subscore.Repo,
      self(),
      Process.whereis(SignalCollector)
    )

    # Flush any stale signals (now that sandbox allows the write)
    SignalCollector.flush()

    {:ok, org} = Accounts.create_organization(%{name: "Signal Test Org"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "signal-#{System.unique_integer([:positive])}@test.com",
        password: "password123",
        organization_id: org.id
      })

    %{org: org, user: user}
  end

  defp build_signal(org, user, type \\ "card_clicked") do
    %{
      organization_id: org.id,
      user_id: user.id,
      signal_type: type,
      entity_type: "contract",
      entity_id: Ecto.UUID.generate()
    }
  end

  describe "record/1" do
    test "buffers a signal without writing to the database", %{org: org, user: user} do
      signal = build_signal(org, user)

      assert :ok = SignalCollector.record(signal)
      # Give the async cast time to process
      Process.sleep(20)

      assert SignalCollector.buffer_size() == 1

      # Verify nothing written to DB yet
      count =
        Subscore.Intelligence.BehavioralSignal
        |> where([s], s.organization_id == ^org.id)
        |> Repo.aggregate(:count)

      assert count == 0
    end

    test "buffers multiple signals", %{org: org, user: user} do
      for _ <- 1..5 do
        SignalCollector.record(build_signal(org, user))
      end

      Process.sleep(20)

      assert SignalCollector.buffer_size() == 5
    end
  end

  describe "flush/0" do
    test "writes buffered signals to the database and clears the buffer", %{org: org, user: user} do
      for _ <- 1..3 do
        SignalCollector.record(build_signal(org, user))
      end

      Process.sleep(20)
      assert SignalCollector.buffer_size() == 3

      count = SignalCollector.flush()
      assert count == 3

      # Buffer is empty after flush
      assert SignalCollector.buffer_size() == 0

      # Signals persisted in DB
      db_count =
        Subscore.Intelligence.BehavioralSignal
        |> where([s], s.organization_id == ^org.id)
        |> Repo.aggregate(:count)

      assert db_count == 3
    end

    test "returns 0 when buffer is empty" do
      assert SignalCollector.flush() == 0
    end
  end

  describe "auto-flush at threshold" do
    test "flushes automatically when buffer reaches 50 signals", %{org: org, user: user} do
      for _ <- 1..50 do
        SignalCollector.record(build_signal(org, user))
      end

      # Auto-flush happens inside the cast handler after the 50th insert
      Process.sleep(100)

      assert SignalCollector.buffer_size() == 0

      db_count =
        Subscore.Intelligence.BehavioralSignal
        |> where([s], s.organization_id == ^org.id)
        |> Repo.aggregate(:count)

      assert db_count == 50
    end
  end
end
