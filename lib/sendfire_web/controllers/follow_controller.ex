defmodule SendfireWeb.FollowController do
  use SendfireWeb, :controller

  alias Sendfire.Missions
  alias Sendfire.Missions.MissionaryProfile
  alias Sendfire.Social

  def create(conn, %{"type" => "missionary", "id" => id}) do
    user = conn.assigns.current_scope.user
    profile = Missions.get_profile!(id)
    name = MissionaryProfile.display_name(profile)

    cond do
      profile.user_id == user.id ->
        conn
        |> put_flash(:error, "You can't follow your own missionary")
        |> redirect_back()

      not MissionaryProfile.visible_to?(profile, user) ->
        conn
        |> put_flash(:error, "This missionary profile is not available to follow.")
        |> redirect_back()

      Social.following?(user, profile) ->
        conn
        |> put_flash(:info, "You are already following #{name}")
        |> redirect_back()

      true ->
        {:ok, _} = Social.follow_profile(user, profile)

        conn
        |> put_flash(:success, "You are now following #{name}")
        |> redirect_back()
    end
  end

  def create(conn, _params) do
    not_found(conn)
  end

  def delete(conn, %{"type" => "missionary", "id" => id}) do
    user = conn.assigns.current_scope.user
    profile = Missions.get_profile!(id)
    name = MissionaryProfile.display_name(profile)

    case Social.unfollow_profile(user, profile) do
      {:ok, _} ->
        conn
        |> put_flash(:success, "You unfollowed #{name}")
        |> redirect_back()

      {:error, :not_following} ->
        conn
        |> put_flash(:error, "You are not following this missionary.")
        |> redirect_back()
    end
  end

  def delete(conn, _params) do
    not_found(conn)
  end

  def followers(conn, %{"type" => "missionary", "id" => id}) do
    profile = Missions.get_profile!(id)
    followers = Social.followers(profile)

    render(conn, :followers,
      page_title: "Followers",
      followable: profile,
      followers: followers,
      type: "missionary",
      title: MissionaryProfile.display_name(profile)
    )
  end

  def followers(conn, _params), do: not_found(conn)

  def following(conn, _params) do
    user = conn.assigns.current_scope.user

    following_missionaries = Social.followed_profiles(user)

    render(conn, :following,
      page_title: "Following",
      following_missionaries: following_missionaries,
      following_missionaries_count: length(following_missionaries)
    )
  end

  defp redirect_back(conn) do
    referer =
      conn
      |> get_req_header("referer")
      |> List.first()

    to =
      case referer do
        nil -> ~p"/missionaries"
        url -> URI.parse(url).path || ~p"/missionaries"
      end

    redirect(conn, to: to)
  end

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> put_view(html: SendfireWeb.ErrorHTML)
    |> render(:"404")
  end
end
