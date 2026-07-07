defmodule SendfireWeb.AuthFlowTest do
  use SendfireWeb.ConnCase, async: false

  import Sendfire.AccountsFixtures

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User

  describe "registration" do
    test "GET /register renders the registration form", %{conn: conn} do
      conn = get(conn, ~p"/register")
      response = html_response(conn, 200)
      assert response =~ "I am a"
      assert response =~ "Supporter - I want to pray and support missionaries"
      assert response =~ "Missionary - I am serving on the mission field"
    end

    test "supporter registration logs in and redirects to dashboard", %{conn: conn} do
      email = unique_user_email()

      conn =
        post(conn, ~p"/register", %{
          "name" => "New Supporter",
          "email" => email,
          "password" => "password",
          "password_confirmation" => "password",
          "role" => "0",
          "terms" => "1"
        })

      assert redirected_to(conn) == ~p"/dashboard"
      user = Accounts.get_user_by_email(email)
      assert User.supporter?(user)
      assert User.pending?(user)
    end

    test "missionary registration redirects to verify-email and creates profile", %{conn: conn} do
      email = unique_user_email()

      conn =
        post(conn, ~p"/register", %{
          "name" => "New Missionary",
          "email" => email,
          "password" => "password",
          "password_confirmation" => "password",
          "role" => "1",
          "terms" => "1"
        })

      assert redirected_to(conn) == ~p"/verify-email"
      user = Accounts.get_user_by_email(email)
      assert User.missionary?(user)

      profile = Sendfire.Missions.get_profile_by_user(user)
      assert profile
      refute profile.accepting_messages
      assert profile.safety_mode == 1
    end

    test "registration requires accepting the terms", %{conn: conn} do
      conn =
        post(conn, ~p"/register", %{
          "name" => "No Terms",
          "email" => unique_user_email(),
          "password" => "password",
          "password_confirmation" => "password",
          "role" => "0"
        })

      assert html_response(conn, 422) =~ "You must agree to the terms of service."
    end
  end

  describe "login" do
    test "GET /login renders", %{conn: conn} do
      conn = get(conn, ~p"/login")
      response = html_response(conn, 200)
      assert response =~ "Remember me"
      assert response =~ "Forgot your password?"
    end

    test "logs in with valid credentials and tracks sign in", %{conn: conn} do
      user = user_fixture()

      conn =
        post(conn, ~p"/login", %{"email" => user.email, "password" => valid_user_password()})

      assert redirected_to(conn) == ~p"/dashboard"

      user = Accounts.get_user!(user.id)
      assert user.sign_in_count == 1
      assert user.current_sign_in_at
    end

    test "rejects invalid credentials without disclosing account existence", %{conn: conn} do
      user = user_fixture()

      conn = post(conn, ~p"/login", %{"email" => user.email, "password" => "wrong-password"})

      assert html_response(conn, 422) =~ "These credentials do not match our records."
    end

    test "logout redirects home", %{conn: conn} do
      user = user_fixture()
      conn = conn |> log_in_user(user) |> post(~p"/logout")
      assert redirected_to(conn) == ~p"/"
    end
  end

  describe "email verification" do
    test "unverified users are redirected from the dashboard to /verify-email", %{conn: conn} do
      user = unconfirmed_user_fixture()
      conn = conn |> log_in_user(user) |> get(~p"/dashboard")
      assert redirected_to(conn) == ~p"/verify-email"
    end

    test "the emailed link verifies the account", %{conn: conn} do
      user = unconfirmed_user_fixture()

      token =
        extract_user_token(fn url ->
          Accounts.deliver_user_confirmation_instructions(user, url)
        end)

      conn = conn |> log_in_user(user) |> get(~p"/verify-email/#{token}")
      assert redirected_to(conn) == "/dashboard?verified=1"

      user = Accounts.get_user!(user.id)
      assert user.confirmed_at
      # supporter auto-approval on verify
      assert User.approved?(user)
    end

    test "status endpoint reports verification state", %{conn: conn} do
      user = unconfirmed_user_fixture()
      conn = conn |> log_in_user(user) |> get(~p"/verify-email/status")
      assert %{"verified" => false} = json_response(conn, 200)
    end
  end

  describe "password reset" do
    test "full flow via /forgot-password and /reset-password", %{conn: conn} do
      user = user_fixture()

      conn = post(conn, ~p"/forgot-password", %{"email" => user.email})
      assert redirected_to(conn) == ~p"/forgot-password"

      token =
        extract_user_token(fn url ->
          Accounts.deliver_user_reset_password_instructions(user, url)
        end)

      conn = build_conn() |> get(~p"/reset-password/#{token}")
      assert html_response(conn, 200) =~ "Reset Password"

      conn =
        build_conn()
        |> post(~p"/reset-password", %{
          "token" => token,
          "password" => "brand-new-password",
          "password_confirmation" => "brand-new-password"
        })

      assert redirected_to(conn) == ~p"/login"
      assert Accounts.get_user_by_email_and_password(user.email, "brand-new-password")
    end
  end

  describe "route protection" do
    test "guests are redirected to login for authed routes", %{conn: conn} do
      for path <- [~p"/dashboard", ~p"/profile", ~p"/messages", ~p"/user/following"] do
        conn = get(build_conn() |> Plug.Test.init_test_session(%{}), path)
        assert redirected_to(conn) == ~p"/login"
        _ = conn
      end

      _ = conn
    end

    test "non-admins get 403 from admin routes", %{conn: conn} do
      user = user_fixture()
      conn = conn |> log_in_user(user) |> get(~p"/admin/dashboard")
      assert conn.status == 403
    end

    test "admins can access the admin dashboard", %{conn: conn} do
      admin = admin_fixture()
      conn = conn |> log_in_user(admin) |> get(~p"/admin/dashboard")
      assert html_response(conn, 200)
    end
  end
end
