defmodule SendfireWeb.UserRegistrationController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User
  alias Sendfire.Missions
  alias SendfireWeb.UserAuth

  def new(conn, _params) do
    organizations = Accounts.list_approved_organizations()
    changeset = Accounts.change_user_registration(%User{})

    render(conn, :new, changeset: changeset, organizations: organizations, old: %{})
  end

  def create(conn, params) do
    user_params = %{
      "name" => params["name"],
      "email" => params["email"],
      "password" => params["password"],
      "password_confirmation" => params["password_confirmation"],
      "role" => parse_int(params["role"]),
      "organization_id" => presence(params["organization_id"])
    }

    if params["terms"] in [nil, ""] do
      changeset =
        %User{}
        |> Accounts.change_user_registration(user_params)
        |> Ecto.Changeset.add_error(:terms, "You must agree to the terms of service.")
        |> Map.put(:action, :insert)

      render_new(conn, changeset, params)
    else
      case Accounts.register_user(user_params) do
        {:ok, user} ->
          if User.missionary?(user) do
            Missions.ensure_profile_for(user, user.organization_id)
          end

          Accounts.deliver_user_confirmation_instructions(
            user,
            &url(~p"/verify-email/#{&1}")
          )

          {:ok, user} = Accounts.track_sign_in(user, ip_string(conn))

          conn =
            if User.missionary?(user) do
              put_session(conn, :user_return_to, ~p"/verify-email")
            else
              conn
              |> put_flash(
                :success,
                "Welcome to SendFire.org. Please verify your email so you can start praying for missionaries and encouraging Gospel workers."
              )
              |> put_session(:user_return_to, ~p"/dashboard")
            end

          UserAuth.log_in_user(conn, user)

        {:error, %Ecto.Changeset{} = changeset} ->
          render_new(conn, changeset, params)
      end
    end
  end

  defp render_new(conn, changeset, params) do
    organizations = Accounts.list_approved_organizations()

    conn
    |> put_status(422)
    |> render(:new, changeset: changeset, organizations: organizations, old: params)
  end

  defp parse_int(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} -> n
      _ -> nil
    end
  end

  defp parse_int(value), do: value

  defp presence(nil), do: nil
  defp presence(""), do: nil
  defp presence(value), do: value

  defp ip_string(conn) do
    conn.remote_ip |> :inet.ntoa() |> to_string()
  end
end
