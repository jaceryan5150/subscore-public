defmodule Subscore.AuthHelper do
  @moduledoc """
  Shared test helper for generating Supabase-style JWTs.

  Replaces Guardian.encode_and_sign/1 in all controller and channel tests.
  Uses the same HS256 signing as the SupabaseAuth plug with the test secret
  configured in config/test.exs.
  """

  @jwt_secret "test-supabase-jwt-secret-at-least-32-chars"

  @doc """
  Generate a valid Supabase JWT for the given user.

  The user must have a `supabase_user_id` field set — if nil, one is generated
  and the user record is updated in the database.

  Returns `{:ok, token, claims}` to match the Guardian return signature,
  making migration a simple find-and-replace.
  """
  @spec encode_and_sign(map()) :: {:ok, String.t(), map()}
  def encode_and_sign(user) do
    sub = user.supabase_user_id || ensure_supabase_id(user)

    claims = %{
      "sub" => sub,
      "exp" => System.os_time(:second) + 3600,
      "aud" => "authenticated",
      "role" => "authenticated",
      "email" => user.email
    }

    signer = Joken.Signer.create("HS256", @jwt_secret)
    {:ok, token, signed_claims} = Joken.encode_and_sign(claims, signer)
    {:ok, token, signed_claims}
  end

  defp ensure_supabase_id(user) do
    supabase_id = "test-supabase-#{Ecto.UUID.generate()}"

    user
    |> Ecto.Changeset.change(%{supabase_user_id: supabase_id})
    |> Subscore.Repo.update!()

    supabase_id
  end
end
