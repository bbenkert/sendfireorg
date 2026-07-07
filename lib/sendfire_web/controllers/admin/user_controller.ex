defmodule SendfireWeb.Admin.UserController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User
  alias Sendfire.Missions
  alias Sendfire.Notifications

  def index(conn, params) do
    users = Accounts.list_users(params)

    render(conn, :index,
      page_title: "Manage Users",
      users: users,
      selected_role: params["role"],
      selected_status: params["status"],
      params: params
    )
  end

  def show(conn, %{"id" => id}) do
    user = Accounts.get_user_with_associations!(id)

    {prayer_requests, updates} =
      case user.missionary_profile do
        nil ->
          {[], []}

        profile ->
          {Sendfire.Prayers.list_profile_prayer_requests(profile) |> Enum.take(5),
           Missions.recent_updates_for_user(user, 5)}
      end

    render(conn, :show,
      page_title: user.name,
      user: user,
      prayer_requests: prayer_requests,
      updates: updates,
      organizations: Accounts.list_organizations()
    )
  end

  def update(conn, %{"id" => id} = params) do
    user = Accounts.get_user_with_associations!(id)
    original_status = user.status

    attrs = %{
      "name" => params["name"] || user.name,
      "email" => params["email"] || user.email,
      "role" => params["role"],
      "status" => params["status"],
      "is_active" => params["is_active"] in ["1", "true", "on"],
      "organization_id" => presence(params["organization_id"])
    }

    case Accounts.admin_update_user(user, attrs) do
      {:ok, updated} ->
        if User.missionary?(updated) do
          Missions.ensure_profile_for(updated, updated.organization_id)
        end

        if User.missionary?(updated) and User.approved?(updated) and
             original_status != User.status_value(:approved) do
          Notifications.create_notification(updated, "missionary_approved", %{})
        end

        conn
        |> put_flash(:success, "User updated successfully.")
        |> redirect(to: ~p"/admin/users/#{updated}")

      {:error, _changeset} ->
        conn
        |> put_flash(:error, "Unable to update user.")
        |> redirect(to: ~p"/admin/users/#{user}")
    end
  end

  defp presence(nil), do: nil
  defp presence(""), do: nil
  defp presence(v), do: v
end
