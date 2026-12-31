defmodule Subscore.Integrations.OAuthManagerTest do
  use Subscore.DataCase, async: true

  alias Subscore.Integrations.OAuthManager

  describe "encrypt_token/1 and decrypt_token/1" do
    test "round-trips a token" do
      token = "ya29.a0AfH6SMBxyz-test-access-token"
      encrypted = OAuthManager.encrypt_token(token)

      assert is_binary(encrypted)
      assert encrypted != token
      assert {:ok, ^token} = OAuthManager.decrypt_token(encrypted)
    end

    test "different tokens produce different ciphertexts" do
      token_a = "token-a-#{System.unique_integer()}"
      token_b = "token-b-#{System.unique_integer()}"

      encrypted_a = OAuthManager.encrypt_token(token_a)
      encrypted_b = OAuthManager.encrypt_token(token_b)

      assert encrypted_a != encrypted_b
    end

    test "returns :error for corrupted ciphertext" do
      assert :error = OAuthManager.decrypt_token("not-valid-ciphertext")
    end

    test "returns :error for empty binary" do
      assert :error = OAuthManager.decrypt_token(<<>>)
    end
  end

  describe "token_expiring?/1" do
    test "returns false when expires_at is nil" do
      refute OAuthManager.token_expiring?(%{expires_at: nil})
    end

    test "returns false when token is not expiring soon" do
      future = DateTime.add(DateTime.utc_now(), 3600, :second)
      refute OAuthManager.token_expiring?(%{expires_at: future})
    end

    test "returns true when token expires within threshold" do
      soon = DateTime.add(DateTime.utc_now(), 60, :second)
      assert OAuthManager.token_expiring?(%{expires_at: soon})
    end

    test "returns true when token is already expired" do
      past = DateTime.add(DateTime.utc_now(), -60, :second)
      assert OAuthManager.token_expiring?(%{expires_at: past})
    end
  end

  describe "get_valid_access_token/1" do
    test "returns error when no token present" do
      assert {:error, :no_token} = OAuthManager.get_valid_access_token(%{oauth_token: nil})
    end

    test "decrypts and returns non-expiring token" do
      access_token = "test-access-token-valid"
      encrypted = OAuthManager.encrypt_token(access_token)

      connection = %{
        oauth_token: %{
          access_token_encrypted: encrypted,
          expires_at: DateTime.add(DateTime.utc_now(), 3600, :second),
          refresh_token_encrypted: nil
        },
        provider: "google"
      }

      assert {:ok, ^access_token} = OAuthManager.get_valid_access_token(connection)
    end
  end
end
