defmodule SendfireWeb.DashboardController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User
  alias Sendfire.Messaging
  alias Sendfire.Missions
  alias Sendfire.Prayers
  alias Sendfire.Social

  def index(conn, _params) do
    user = conn.assigns.current_scope.user

    path =
      case User.role_key(user) do
        :admin -> ~p"/admin/dashboard"
        :missionary -> ~p"/dashboard/missionary"
        :organization_admin -> ~p"/dashboard/organization-admin"
        _ -> ~p"/dashboard/supporter"
      end

    redirect(conn, to: path)
  end

  def supporter(conn, _params) do
    user = conn.assigns.current_scope.user

    followed_profiles = Social.followed_profiles(user)
    followed_user_ids = followed_profiles |> Enum.map(& &1.user_id) |> Enum.uniq()
    followed_profile_ids = Enum.map(followed_profiles, & &1.id)

    latest_updates = Missions.list_updates_from_users(followed_user_ids, 10)
    latest_prayer_requests = Prayers.list_open_for_profiles(followed_profile_ids, 12)
    open_prayer_requests_count = Prayers.count_open_for_profiles(followed_profile_ids)
    recent_prayer_activity = Prayers.recent_user_prayer_actions(user, 5)
    recommended_missionaries = Social.recommended_profiles(user, followed_user_ids, 8)
    recent_messages = Messaging.recent_messages(user, 5)
    unread_messages_count = Messaging.unread_count(user)

    prayed_ids =
      latest_prayer_requests
      |> Enum.filter(&Prayers.prayed?(user, &1))
      |> MapSet.new(& &1.id)

    prayer_counts =
      Map.new(latest_prayer_requests, fn pr -> {pr.id, Prayers.prayer_count(pr)} end)

    stats = %{
      following_count: length(followed_profiles),
      total_updates: length(latest_updates),
      total_prayer_requests: open_prayer_requests_count,
      prayers_offered: Prayers.user_prayer_count(user)
    }

    render(conn, :supporter,
      page_title: "Supporter Dashboard",
      followed_missionary_profiles: followed_profiles,
      latest_updates: latest_updates,
      latest_prayer_requests: latest_prayer_requests,
      recent_prayer_activity: recent_prayer_activity,
      recommended_missionaries: recommended_missionaries,
      recent_messages: recent_messages,
      unread_messages_count: unread_messages_count,
      prayed_ids: prayed_ids,
      prayer_counts: prayer_counts,
      stats: stats
    )
  end

  def missionary(conn, _params) do
    user = conn.assigns.current_scope.user

    cond do
      not User.missionary?(user) ->
        redirect(conn, to: ~p"/dashboard")

      not User.approved?(user) ->
        Missions.ensure_profile_for(user, user.organization_id)

        conn
        |> put_flash(
          :info,
          "Your missionary account is pending approval. Complete the required steps to unlock your dashboard."
        )
        |> redirect(to: ~p"/missionary/onboarding")

      true ->
        profile = Missions.ensure_profile_for(user, user.organization_id)
        profile = Sendfire.Repo.preload(profile, [:user, :organization])

        recent_updates = Missions.recent_updates_for_user(user, 10)

        prayer_requests = Prayers.list_profile_prayer_requests(profile) |> Enum.take(8)

        prayer_counts =
          Map.new(prayer_requests, fn pr -> {pr.id, Prayers.prayer_count(pr)} end)

        follows = Social.follows_for_profile(profile)
        recent_supporters = Enum.take(follows, 5)
        unread_messages_count = Messaging.unread_count(user)
        recent_messages = Messaging.recent_messages(user, 8)

        month_ago = DateTime.add(DateTime.utc_now(), -30, :day)

        stats = %{
          supporters_count: length(follows),
          updates_count: length(recent_updates),
          prayer_requests_count: length(prayer_requests),
          total_prayers: prayer_counts |> Map.values() |> Enum.sum(),
          unread_messages: unread_messages_count
        }

        monthly_stats = %{
          updates_this_month: Missions.count_updates_for_user_since(user, month_ago),
          prayers_this_month:
            prayer_requests
            |> Enum.filter(&(DateTime.compare(&1.inserted_at, month_ago) in [:gt, :eq]))
            |> Enum.map(&Map.get(prayer_counts, &1.id, 0))
            |> Enum.sum(),
          new_followers_this_month:
            Enum.count(follows, &(DateTime.compare(&1.inserted_at, month_ago) in [:gt, :eq]))
        }

        render(conn, :missionary,
          page_title: "Missionary Dashboard",
          missionary_profile: profile,
          recent_updates: recent_updates,
          recent_prayer_requests: prayer_requests,
          prayer_counts: prayer_counts,
          recent_messages: recent_messages,
          followers: follows,
          recent_supporters: recent_supporters,
          stats: stats,
          monthly_stats: monthly_stats
        )
    end
  end

  def organization_admin(conn, _params) do
    user = conn.assigns.current_scope.user

    cond do
      not User.organization_admin?(user) ->
        redirect(conn, to: ~p"/dashboard")

      user.organization_id == nil ->
        conn
        |> put_flash(
          :info,
          "Your organization has not been assigned yet. Please contact an administrator."
        )
        |> redirect(to: ~p"/dashboard/supporter")

      true ->
        organization = Accounts.get_organization(user.organization_id)

        if organization == nil do
          conn
          |> put_flash(
            :info,
            "Your organization has not been assigned yet. Please contact an administrator."
          )
          |> redirect(to: ~p"/dashboard/supporter")
        else
          pending_verifications = Missions.profiles_for_organization(organization.id, "pending")
          verified_members = Missions.profiles_for_organization(organization.id, "verified")
          all_members = Missions.profiles_for_organization(organization.id)
          recent_messages = Messaging.recent_messages(user, 5)
          unread_messages_count = Messaging.unread_count(user)

          stats = %{
            total_members: length(all_members),
            verified_members: length(verified_members),
            pending_verifications: length(pending_verifications),
            unread_messages: unread_messages_count
          }

          render(conn, :organization_admin,
            page_title: "Organization Dashboard",
            organization: organization,
            pending_verifications: pending_verifications,
            verified_members: verified_members,
            all_members: all_members,
            recent_messages: recent_messages,
            stats: stats
          )
        end
    end
  end
end
