defmodule SubscoreWeb.ChannelCase do
  @moduledoc """
  Test case template for Phoenix Channel tests.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ChannelTest
      import SubscoreWeb.ChannelCase

      @endpoint SubscoreWeb.Endpoint
    end
  end

  setup tags do
    Subscore.DataCase.setup_sandbox(tags)
    :ok
  end
end
