defmodule Subscore.AuthTest do
  use Subscore.DataCase, async: true

  alias Subscore.Accounts
  alias Subscore.Auth.Guardian

  setup do
    {:ok, org} = Accounts.create_organization(%{name: "Auth Test LLC"})

    {:ok, user} =
      Accounts.create_user(%{
        email: "auth-test-#{System.unique_integer()}@subscore.app",
        password: "password123",
        organization_id: org.id
      })

    %{user: user}
  end

  test "encode and decode JWT token", %{user: user} do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)
    assert is_binary(token)

    {:ok, claims} = Guardian.decode_and_verify(token)
    assert claims["sub"] == user.id
  end

  test "resource_from_claims returns user", %{user: user} do
    {:ok, token, _claims} = Guardian.encode_and_sign(user)
    {:ok, claims} = Guardian.decode_and_verify(token)
    {:ok, found_user} = Guardian.resource_from_claims(claims)
    assert found_user.id == user.id
  end
end
