defmodule Subscore.Repo do
  use Ecto.Repo,
    otp_app: :subscore,
    adapter: Ecto.Adapters.Postgres
end
