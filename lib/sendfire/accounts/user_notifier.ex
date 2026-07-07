defmodule Sendfire.Accounts.UserNotifier do
  import Swoosh.Email

  alias Sendfire.Mailer
  alias Sendfire.Accounts.User

  # Delivers the email using the application mailer.
  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from({"SendFire.org", "no-reply@sendfire.org"})
      |> subject(subject)
      |> text_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_update_email_instructions(user, url) do
    deliver(user.email, "Update email instructions", """

    ==============================

    Hi #{user.email},

    You can change your email by visiting the URL below:

    #{url}

    If you didn't request this change, please ignore this.

    ==============================
    """)
  end

  @doc """
  Deliver instructions to log in with a magic link.
  """
  def deliver_login_instructions(user, url) do
    case user do
      %User{confirmed_at: nil} -> deliver_confirmation_instructions(user, url)
      _ -> deliver_magic_link_instructions(user, url)
    end
  end

  defp deliver_magic_link_instructions(user, url) do
    deliver(user.email, "Log in instructions", """

    ==============================

    Hi #{user.email},

    You can log into your account by visiting the URL below:

    #{url}

    If you didn't request this email, please ignore this.

    ==============================
    """)
  end

  @doc """
  Deliver instructions to confirm/verify a user's email address.
  """
  def deliver_confirmation_instructions(user, url) do
    deliver(user.email, "Verify Email Address", """

    ==============================

    Hi #{user.name || user.email},

    Please click the link below to verify your email address.

    #{url}

    If you did not create an account, no further action is required.

    ==============================
    """)
  end

  @doc """
  Deliver instructions to reset a user's password.
  """
  def deliver_reset_password_instructions(user, url) do
    deliver(user.email, "Reset Password Notification", """

    ==============================

    Hi #{user.name || user.email},

    You are receiving this email because we received a password reset
    request for your account.

    You can reset your password by visiting the URL below:

    #{url}

    If you did not request a password reset, no further action is required.

    ==============================
    """)
  end
end
