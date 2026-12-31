defmodule SubscoreWeb.UserSocket do
  use Phoenix.Socket

  channel "analysis:*", SubscoreWeb.AnalysisChannel
  channel "workspace:*", SubscoreWeb.WorkspaceChannel
  channel "substrate:*", SubscoreWeb.SubstrateChannel
  channel "integration:*", SubscoreWeb.IntegrationChannel

  @doc """
  Connect to the socket using a JWT token in connect params.
  Validates the Supabase HS256 JWT and provisions the user.
  """
  @impl true
  def connect(%{"token" => token}, socket, _connect_info) do
    with {:ok, claims} <- verify_supabase_token(token),
         {:ok, user} <- Subscore.Accounts.Provisioner.find_or_create(claims["sub"], claims) do
      socket =
        socket
        |> assign(:user_id, user.id)
        |> assign(:organization_id, user.organization_id)

      {:ok, socket}
    else
      _ -> :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(socket), do: "user_socket:#{socket.assigns.user_id}"

  defp verify_supabase_token(token) do
    secret =
      Application.get_env(:subscore, :supabase, [])
      |> Keyword.fetch!(:jwt_secret)

    signer = Joken.Signer.create("HS256", secret)

    case Joken.verify(token, signer) do
      {:ok, %{"exp" => exp} = claims} when is_integer(exp) ->
        if exp > System.os_time(:second), do: {:ok, claims}, else: {:error, :expired}

      {:ok, claims} ->
        {:ok, claims}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
