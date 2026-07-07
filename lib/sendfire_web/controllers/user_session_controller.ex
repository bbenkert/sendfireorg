defmodule SendfireWeb.UserSessionController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User
  alias SendfireWeb.UserAuth

  def new(conn, _params) do
    render(conn, :new, error_message: nil)
  end

  def create(conn, %{"email" => email, "password" => password} = params) do
    if user = Accounts.get_user_by_email_and_password(email, password) do
      {:ok, user} = Accounts.track_sign_in(user, ip_string(conn))

      remember_params =
        if params["remember"] in ["on", "1", "true"], do: %{"remember_me" => "true"}, else: %{}

      conn
      |> status_flash(user)
      |> UserAuth.log_in_user(user, remember_params)
    else
      # In order to prevent user enumeration attacks, don't disclose whether the email is registered.
      conn
      |> put_status(422)
      |> render(:new, error_message: "These credentials do not match our records.")
    end
  end

  defp status_flash(conn, user) do
    cond do
      User.pending?(user) and User.supporter?(user) ->
        put_flash(
          conn,
          :info,
          "Please verify your email address to activate your supporter account."
        )

      User.pending?(user) ->
        put_flash(
          conn,
          :info,
          "Your account is pending approval. Some features may be limited until approval."
        )

      User.flagged?(user) ->
        put_flash(
          conn,
          :warning,
          "Your account is under review. Please contact support if you have questions."
        )

      true ->
        conn
    end
  end

  def delete(conn, _params) do
    conn
    |> UserAuth.log_out_user()
  end

  def confirm_password_form(conn, _params) do
    render(conn, :confirm_password, error_message: nil)
  end

  def confirm_password(conn, %{"password" => password}) do
    user = conn.assigns.current_scope.user

    if User.valid_password?(user, password) do
      conn
      |> put_session(:password_confirmed_at, System.system_time(:second))
      |> redirect(to: get_session(conn, :user_return_to) || ~p"/dashboard")
    else
      render(conn, :confirm_password, error_message: "The provided password is incorrect.")
    end
  end

  defp ip_string(conn) do
    conn.remote_ip |> :inet.ntoa() |> to_string()
  end
end
