defmodule SendfireWeb.Admin.DashboardController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Prayers
  alias Sendfire.Social

  def index(conn, _params) do
    start_of_month = start_of_month()

    total_users = Accounts.count_users()
    total_prayer_requests = Prayers.count_prayer_requests()
    total_prayer_actions = Prayers.count_prayer_actions()
    engaged_users = Prayers.count_engaged_users()

    stats = %{
      total_users: total_users,
      total_missionaries: Accounts.count_users_by_role(:missionary),
      total_supporters: Accounts.count_users_by_role(:supporter),
      new_users_this_month: Accounts.count_users_since(start_of_month),
      active_missionaries: Accounts.count_missionaries_by_status(:approved),
      pending_missionaries: Accounts.count_missionaries_by_status(:pending),
      new_missionaries_this_month: Accounts.count_missionaries_since(start_of_month),
      total_prayer_requests: total_prayer_requests,
      active_prayer_requests: Prayers.count_prayer_requests_by_status(0),
      urgent_prayer_requests: Prayers.count_urgent_prayer_requests(),
      total_organizations: Accounts.count_organizations(),
      active_organizations: Accounts.count_active_organizations(),
      total_follows: Social.count_follows(),
      user_engagement_rate:
        if(total_users > 0, do: Float.round(engaged_users / total_users * 100, 1), else: 0.0),
      avg_prayers_per_request:
        if(total_prayer_requests > 0,
          do: Float.round(total_prayer_actions / total_prayer_requests, 1),
          else: 0.0
        ),
      total_prayer_actions: total_prayer_actions
    }

    render(conn, :index,
      page_title: "Admin Dashboard",
      stats: stats,
      recent_users: Accounts.recent_users(5),
      recent_prayer_requests: Prayers.recent_prayer_requests_admin(5),
      most_prayed_requests: Prayers.most_prayed_requests(5),
      recent_organizations: Accounts.recent_organizations(5),
      recent_follows: Social.recent_follows(5)
    )
  end

  defp start_of_month do
    now = DateTime.utc_now()
    {:ok, dt} = DateTime.new(Date.beginning_of_month(DateTime.to_date(now)), ~T[00:00:00])
    dt
  end
end
