defmodule Subscore.KernelTest do
  use ExUnit.Case, async: true

  test "kernel supervisor is running" do
    assert Process.whereis(Subscore.Kernel.Supervisor) |> is_pid()
  end

  test "event bus (PubSub) is running" do
    assert Process.whereis(Subscore.PubSub) |> is_pid()
  end

  test "can broadcast and receive events via PubSub" do
    Phoenix.PubSub.subscribe(Subscore.PubSub, "test:events")

    Phoenix.PubSub.broadcast(Subscore.PubSub, "test:events", %{
      event: :test_event,
      data: "hello"
    })

    assert_receive %{event: :test_event, data: "hello"}, 1000
  end

  test "audit logger is running" do
    assert Process.whereis(Subscore.Kernel.AuditLogger) |> is_pid()
  end
end
