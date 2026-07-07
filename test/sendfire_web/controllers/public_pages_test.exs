defmodule SendfireWeb.PublicPagesTest do
  use SendfireWeb.ConnCase, async: false

  import Sendfire.AccountsFixtures

  describe "missionaries directory" do
    test "lists verified missionaries", %{conn: conn} do
      missionary = missionary_fixture(%{"name" => "Jane Fieldworker"})
      missionary_profile_fixture(missionary)

      conn = get(conn, ~p"/missionaries")
      assert html_response(conn, 200) =~ "Jane Fieldworker"
    end

    test "shows the missionary profile page", %{conn: conn} do
      missionary = missionary_fixture(%{"name" => "John Serve"})
      missionary_profile_fixture(missionary)

      conn = get(conn, ~p"/missionaries/#{missionary.id}")
      assert html_response(conn, 200) =~ "John Serve"
    end

    test "404s for unverified missionaries", %{conn: conn} do
      missionary = unconfirmed_user_fixture(%{"role" => 1})
      missionary_profile_fixture(missionary)

      conn = get(conn, ~p"/missionaries/#{missionary.id}")
      assert conn.status == 404
    end
  end

  describe "prayer requests" do
    setup do
      missionary = missionary_fixture()
      profile = missionary_profile_fixture(missionary)
      %{missionary: missionary, profile: profile}
    end

    test "index lists public requests", %{conn: conn, profile: profile} do
      prayer_request_fixture(profile, %{title: "A very public request"})

      conn = get(conn, ~p"/prayer-requests")
      assert html_response(conn, 200) =~ "A very public request"
    end

    test "show renders a public request", %{conn: conn, profile: profile} do
      pr = prayer_request_fixture(profile)

      conn = get(conn, ~p"/prayer-requests/#{pr.id}")
      assert html_response(conn, 200) =~ pr.title
    end

    test "hidden requests redirect with an alert", %{conn: conn, profile: profile} do
      pr = prayer_request_fixture(profile, %{visibility: "private"})

      conn = get(conn, ~p"/prayer-requests/#{pr.id}")
      assert redirected_to(conn) == ~p"/prayer-requests"

      assert Phoenix.Flash.get(conn.assigns.flash, :alert) =~
               "You don't have permission to view this prayer request."
    end
  end

  describe "prayer actions" do
    setup %{conn: conn} do
      missionary = missionary_fixture()
      profile = missionary_profile_fixture(missionary)
      supporter = supporter_fixture()
      pr = prayer_request_fixture(profile)

      %{conn: log_in_user(conn, supporter), supporter: supporter, pr: pr, profile: profile}
    end

    test "praying records an action and flashes success", %{conn: conn, pr: pr} do
      conn = post(conn, ~p"/prayer-requests/#{pr.id}/pray")

      assert Phoenix.Flash.get(conn.assigns.flash, :success) =~
               "Thank you for praying! Your prayer has been recorded."
    end

    test "double praying flashes info", %{conn: conn, pr: pr, supporter: supporter} do
      {:ok, _} = Sendfire.Prayers.add_prayer(supporter, pr)

      conn = post(conn, ~p"/prayer-requests/#{pr.id}/pray")

      assert Phoenix.Flash.get(conn.assigns.flash, :info) =~
               "You have already prayed for this request."
    end
  end

  describe "following" do
    test "supporter can follow and unfollow a missionary", %{conn: conn} do
      missionary = missionary_fixture()
      profile = missionary_profile_fixture(missionary)
      supporter = supporter_fixture()
      conn = log_in_user(conn, supporter)

      conn1 = post(conn, ~p"/follow/missionary/#{profile.id}")
      assert Phoenix.Flash.get(conn1.assigns.flash, :success) =~ "You are now following"
      assert Sendfire.Social.following?(supporter, profile)

      conn2 = delete(conn, ~p"/follow/missionary/#{profile.id}")
      assert Phoenix.Flash.get(conn2.assigns.flash, :success) =~ "You unfollowed"
      refute Sendfire.Social.following?(supporter, profile)
    end

    test "cannot follow your own profile", %{conn: conn} do
      missionary = missionary_fixture()
      profile = missionary_profile_fixture(missionary)
      conn = conn |> log_in_user(missionary) |> post(~p"/follow/missionary/#{profile.id}")

      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~
               "You can't follow your own missionary"
    end
  end
end
