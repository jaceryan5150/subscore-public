defmodule Subscore.Auth.Pipeline do
  use Guardian.Plug.Pipeline,
    otp_app: :subscore,
    module: Subscore.Auth.Guardian,
    error_handler: Subscore.Auth.ErrorHandler

  plug Guardian.Plug.VerifyHeader, scheme: "Bearer"
  plug Guardian.Plug.EnsureAuthenticated
  plug Guardian.Plug.LoadResource
end
