defmodule SendfireWeb.EmailVerificationController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User
  alias SendfireWeb.UserAuth

  @doc "Show the verify email prompt (Laravel verification.notice)."
  def notice(conn, _params) do
    user = conn.assigns.current_scope.user

    if user.confirmed_at do
      redirect(conn, to: verification_redirect(user))
    else
      render(conn, :notice)
    end
  end

  @doc "JSON polling endpoint used by the verify-email page (Laravel verification.status)."
  def status(conn, _params) do
    user = Sendfire.Accounts.get_user!(conn.assigns.current_scope.user.id)

    json(conn, %{
      verified: user.confirmed_at != nil,
      redirect_url: verification_redirect(user)
    })
  end

  @doc "Resend the verification email (Laravel verification.send)."
  def send_notification(conn, _params) do
    user = conn.assigns.current_scope.user

    if user.confirmed_at do
      redirect(conn, to: ~p"/dashboard")
    else
      Accounts.deliver_user_confirmation_instructions(
        user,
        &url(~p"/verify-email/#{&1}")
      )

      conn
      |> put_flash(:status, "verification-link-sent")
      |> redirect(to: ~p"/verify-email")
    end
  end

  @doc "Verify the email from the emailed link (Laravel verification.verify)."
  def verify(conn, %{"token" => token}) do
    case Accounts.confirm_user(token) do
      {:ok, user} ->
        current_user = conn.assigns.current_scope && conn.assigns.current_scope.user

        if current_user && current_user.id == user.id do
          redirect(conn, to: verification_redirect(user))
        else
          conn
          |> put_session(:user_return_to, verification_redirect(user))
          |> UserAuth.log_in_user(user)
        end

      :error ->
        conn
        |> put_flash(:error, "The verification link is invalid or has expired.")
        |> redirect(to: ~p"/login")
    end
  end

  defp verification_redirect(user) do
    if User.missionary?(user) do
      ~p"/missionary/onboarding?verified=1"
    else
      ~p"/dashboard?verified=1"
    end
  end
end
