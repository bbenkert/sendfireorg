defmodule SendfireWeb.Admin.MissionaryController do
  use SendfireWeb, :controller

  alias Sendfire.Missions
  alias Sendfire.Prayers

  def index(conn, params) do
    missionaries = Missions.admin_list_profiles(params)
    countries = Missions.admin_profile_countries()

    render(conn, :index,
      page_title: "Manage Missionaries",
      missionaries: missionaries,
      filters: params,
      countries: countries,
      params: params
    )
  end

  def show(conn, %{"id" => id}) do
    missionary = Missions.get_profile!(id)
    prayer_requests = Prayers.list_profile_prayer_requests(missionary)

    updates =
      if missionary.user do
        Missions.list_updates_for_user(missionary.user)
      else
        []
      end

    render(conn, :show,
      page_title: "Missionary Profile",
      missionary: missionary,
      prayer_requests: prayer_requests,
      updates: updates
    )
  end

  def delete(conn, %{"id" => id}) do
    missionary = Missions.get_profile!(id)
    {:ok, _} = Missions.delete_profile(missionary)

    conn
    |> put_flash(:success, "Missionary profile deleted successfully.")
    |> redirect(to: ~p"/admin/missionaries")
  end
end
