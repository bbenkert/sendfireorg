defmodule SendfireWeb.PasswordResetController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts

  def new(conn, _params) do
    render(conn, :new)
  end

  def create(conn, %{"email" => email}) do
    if user = Accounts.get_user_by_email(email) do
      Accounts.deliver_user_reset_password_instructions(
        user,
        &url(~p"/reset-password/#{&1}")
      )
    end

    conn
    |> put_flash(:status, "We have emailed your password reset link.")
    |> redirect(to: ~p"/forgot-password")
  end

  def edit(conn, %{"token" => token}) do
    if user = Accounts.get_user_by_reset_password_token(token) do
      render(conn, :edit, token: token, email: user.email, changeset: nil)
    else
      conn
      |> put_flash(:error, "This password reset token is invalid.")
      |> redirect(to: ~p"/forgot-password")
    end
  end

  def update(conn, %{"token" => token} = params) do
    if user = Accounts.get_user_by_reset_password_token(token) do
      case Accounts.reset_user_password(user, %{
             "password" => params["password"],
             "password_confirmation" => params["password_confirmation"]
           }) do
        {:ok, _} ->
          conn
          |> put_flash(:status, "Your password has been reset.")
          |> redirect(to: ~p"/login")

        {:error, changeset} ->
          render(conn, :edit, token: token, email: params["email"], changeset: changeset)
      end
    else
      conn
      |> put_flash(:error, "This password reset token is invalid.")
      |> redirect(to: ~p"/forgot-password")
    end
  end
end
