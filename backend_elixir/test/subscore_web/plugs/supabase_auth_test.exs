defmodule SubscoreWeb.Plugs.SupabaseAuthTest do
  use SubscoreWeb.ConnCase, async: true

  alias SubscoreWeb.Plugs.SupabaseAuth

  @jwt_secret "test-supabase-jwt-secret-at-least-32-chars"

  setup do
    original = Application.get_env(:subscore, :supabase)

    Application.put_env(:subscore, :supabase,
      jwt_secret: @jwt_secret,
      url: "https://test.supabase.co",
      anon_key: "test"
    )

    on_exit(fn -> Application.put_env(:subscore, :supabase, original) end)

    org = insert_org()
    user = insert_user(org, %{supabase_user_id: "test-supabase-uuid"})
    {:ok, org: org, user: user}
  end

  test "authenticates valid JWT and assigns user_id + organization_id", ctx do
    token = sign_test_token(ctx.user.supabase_user_id)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    assert conn.assigns.user_id == ctx.user.id
    assert conn.assigns.organization_id == ctx.org.id
    assert conn.assigns.supabase_user_id == ctx.user.supabase_user_id
    refute conn.halted
  end

  test "returns 401 for missing authorization header" do
    conn =
      build_conn()
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    assert conn.status == 401
    assert conn.halted
  end

  test "returns 401 for invalid JWT" do
    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer invalid.jwt.token")
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    assert conn.status == 401
    assert conn.halted
  end

  test "returns 401 for expired JWT", ctx do
    token = sign_test_token(ctx.user.supabase_user_id, exp: 0)

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    assert conn.status == 401
    assert conn.halted
  end

  test "auto-provisions new user when supabase_user_id is unknown but email is present" do
    # The provisioner creates a new org + user on first login — no 401
    token = sign_test_token("brand-new-supabase-id", email: "newuser@example.com")

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    refute conn.halted
    assert conn.assigns.supabase_user_id == "brand-new-supabase-id"
    assert conn.assigns.user_id != nil
    assert conn.assigns.organization_id != nil
  end

  test "returns 401 when JWT has no email claim and supabase_user_id is unknown" do
    # No email in claims → provisioner cannot find or create user → 401
    token = sign_test_token("unknown-supabase-id")

    conn =
      build_conn()
      |> put_req_header("authorization", "Bearer #{token}")
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    assert conn.status == 401
    assert conn.halted
  end

  test "returns 401 for token without Bearer prefix" do
    token = sign_test_token("some-supabase-id")

    conn =
      build_conn()
      |> put_req_header("authorization", token)
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    assert conn.status == 401
    assert conn.halted
  end

  test "response body contains error key on failure" do
    conn =
      build_conn()
      |> SupabaseAuth.call(SupabaseAuth.init([]))

    body = Jason.decode!(conn.resp_body)
    assert Map.has_key?(body, "error")
  end

  # --- Helpers ---

  defp sign_test_token(sub, opts \\ []) do
    exp = Keyword.get(opts, :exp, System.os_time(:second) + 3600)
    email = Keyword.get(opts, :email)
    signer = Joken.Signer.create("HS256", @jwt_secret)

    base_claims = %{
      "sub" => sub,
      "exp" => exp,
      "aud" => "authenticated",
      "role" => "authenticated"
    }

    claims = if email, do: Map.put(base_claims, "email", email), else: base_claims

    {:ok, token, _claims} = Joken.encode_and_sign(claims, signer)
    token
  end

  defp insert_org do
    {:ok, org} =
      Subscore.Accounts.create_organization(%{
        name: "Test Org #{System.unique_integer([:positive])}"
      })

    org
  end

  defp insert_user(org, extra \\ %{}) do
    uniq = System.unique_integer([:positive])

    attrs =
      Map.merge(
        %{
          email: "test-#{uniq}@example.com",
          password: "password123456",
          first_name: "Test",
          last_name: "User",
          organization_id: org.id
        },
        extra
      )

    {:ok, user} = Subscore.Accounts.create_user(attrs)
    user
  end
end
