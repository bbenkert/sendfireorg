defmodule SendfireWeb.ProfileController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User
  alias Sendfire.Missions
  alias SendfireWeb.UserAuth

  def edit(conn, _params) do
    user =
      conn.assigns.current_scope.user
      |> Sendfire.Repo.preload([:organization, :missionary_profile])

    organizations = organizations_for(user)

    render(conn, :edit,
      page_title: "Profile",
      user: user,
      organizations: organizations,
      changeset: Accounts.change_user_profile(user)
    )
  end

  def security(conn, _params) do
    user = conn.assigns.current_scope.user

    render(conn, :security,
      page_title: "Security",
      user: user,
      password_changeset: nil
    )
  end

  def update(conn, params) do
    user = conn.assigns.current_scope.user

    attrs = %{"name" => params["name"], "email" => params["email"]}

    organization_changed =
      User.missionary?(user) and Map.has_key?(params, "organization_id") and
        to_string(user.organization_id || "") != to_string(params["organization_id"] || "")

    case Accounts.update_user_profile(user, attrs) do
      {:ok, user} ->
        user =
          if organization_changed do
            org_id = presence(params["organization_id"])
            {:ok, user} = Accounts.assign_user_organization(user, org_id)
            Missions.ensure_profile_for(user, org_id)
            user
          else
            user
          end

        _ = user

        conn
        |> put_flash(:status, "profile-updated")
        |> redirect(to: ~p"/profile")

      {:error, changeset} ->
        user = Sendfire.Repo.preload(user, [:organization, :missionary_profile])

        conn
        |> put_status(422)
        |> render(:edit,
          page_title: "Profile",
          user: user,
          organizations: organizations_for(user),
          changeset: changeset
        )
    end
  end

  def update_password(conn, params) do
    user = conn.assigns.current_scope.user

    cond do
      not User.valid_password?(user, params["current_password"] || "") ->
        conn
        |> put_flash(:error, "The provided password does not match your current password.")
        |> redirect(to: ~p"/profile/security")

      true ->
        case Accounts.update_user_password(user, %{
               "password" => params["password"],
               "password_confirmation" => params["password_confirmation"]
             }) do
          {:ok, {_user, _tokens}} ->
            conn
            |> put_flash(:status, "password-updated")
            |> redirect(to: ~p"/profile/security")

          {:error, changeset} ->
            render(conn, :security,
              page_title: "Security",
              user: user,
              password_changeset: %{changeset | action: :update}
            )
        end
    end
  end

  def delete(conn, params) do
    user = conn.assigns.current_scope.user

    if User.valid_password?(user, params["password"] || "") do
      {:ok, _} = Accounts.delete_user(user)

      conn
      |> UserAuth.log_out_user()
    else
      conn
      |> put_flash(:error, "The provided password is incorrect.")
      |> redirect(to: ~p"/profile")
    end
  end

  defp organizations_for(user) do
    organizations = Accounts.list_approved_organizations()

    if user.organization && user.organization.status == "pending" &&
         not Enum.any?(organizations, &(&1.id == user.organization.id)) do
      Enum.sort_by([user.organization | organizations], &String.downcase(&1.name))
    else
      organizations
    end
  end

  defp presence(nil), do: nil
  defp presence(""), do: nil

  defp presence(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} -> n
      _ -> nil
    end
  end

  defp presence(value), do: value
end
