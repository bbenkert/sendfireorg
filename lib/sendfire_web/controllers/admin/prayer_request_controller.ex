defmodule SendfireWeb.Admin.PrayerRequestController do
  use SendfireWeb, :controller

  alias Sendfire.Prayers

  def index(conn, params) do
    prayer_requests = Prayers.admin_list_prayer_requests(params)

    prayer_counts =
      Map.new(prayer_requests.entries, fn pr -> {pr.id, Prayers.prayer_count(pr)} end)

    render(conn, :index,
      page_title: "Manage Prayer Requests",
      prayer_requests: prayer_requests,
      prayer_counts: prayer_counts,
      filters: params,
      params: params
    )
  end

  def show(conn, %{"id" => id}) do
    prayer_request = Prayers.get_prayer_request!(id)
    prayer_actions = Prayers.recent_prayer_actions(prayer_request, 50)

    render(conn, :show,
      page_title: "Prayer Request",
      prayer_request: prayer_request,
      prayer_actions: prayer_actions,
      prayer_count: Prayers.prayer_count(prayer_request)
    )
  end

  def delete(conn, %{"id" => id}) do
    prayer_request = Prayers.get_prayer_request!(id)
    {:ok, _} = Prayers.delete_prayer_request(prayer_request)

    conn
    |> put_flash(:success, "Prayer request deleted successfully.")
    |> redirect(to: ~p"/admin/prayer-requests")
  end
end
