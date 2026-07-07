defmodule SendfireWeb.MissionaryController do
  use SendfireWeb, :controller

  alias Sendfire.Missions
  alias Sendfire.Prayers
  alias Sendfire.Social

  def index(conn, params) do
    viewer = current_user(conn)

    missionaries = Missions.list_missionaries(params)
    filter_options = Missions.missionary_filter_options()
    following_profile_ids = Social.followed_profile_ids(viewer)

    render(conn, :index,
      page_title: "Missionaries",
      missionaries: missionaries,
      countries: filter_options.countries,
      organizations: filter_options.organizations,
      ministry_focuses: filter_options.ministry_focuses,
      following_profile_ids: following_profile_ids,
      params: params
    )
  end

  def show(conn, %{"id" => id}) do
    viewer = current_user(conn)

    case Missions.get_missionary_user(id) do
      nil ->
        conn
        |> put_status(:not_found)
        |> put_view(html: SendfireWeb.ErrorHTML)
        |> render(:"404")

      missionary ->
        profile = missionary.missionary_profile

        updates = Missions.list_public_updates_for_user(missionary, 10)
        prayer_requests = Prayers.list_open_profile_prayer_requests(profile, viewer, 5)

        stats = %{
          supporters_count: Social.followers_count(profile),
          updates_count: Missions.count_public_updates_for_user(missionary),
          prayer_requests_count: Prayers.count_open_profile_prayer_requests(profile, viewer)
        }

        prayer_counts =
          Map.new(prayer_requests, fn pr -> {pr.id, Prayers.prayer_count(pr)} end)

        render(conn, :show,
          page_title: missionary.name,
          missionary: missionary,
          profile: profile,
          updates: updates,
          prayer_requests: prayer_requests,
          prayer_counts: prayer_counts,
          stats: stats,
          following: Social.following?(viewer, profile)
        )
    end
  end

  defp current_user(conn) do
    conn.assigns.current_scope && conn.assigns.current_scope.user
  end
end
