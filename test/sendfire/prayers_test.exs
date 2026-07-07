defmodule Sendfire.PrayersTest do
  use Sendfire.DataCase, async: false

  import Sendfire.AccountsFixtures

  alias Sendfire.Prayers
  alias Sendfire.Prayers.PrayerRequest

  setup do
    missionary = missionary_fixture()
    profile = missionary_profile_fixture(missionary)
    profile = %{profile | user: missionary}
    supporter = supporter_fixture()

    %{missionary: missionary, profile: profile, supporter: supporter}
  end

  describe "create_prayer_request/2" do
    test "creates an open request mapping content->body and urgency strings", %{profile: profile} do
      {:ok, pr} =
        Prayers.create_prayer_request(profile, %{
          "title" => "Test Request",
          "content" => "Please pray for us.",
          "urgency" => "high",
          "tags" => "health, travel"
        })

      assert pr.title == "Test Request"
      assert pr.body == "Please pray for us."
      assert pr.urgency == 2
      assert pr.status == 0
      assert pr.tags == ["health", "travel"]
      assert pr.published_at
    end

    test "requires title and content", %{profile: profile} do
      {:error, changeset} = Prayers.create_prayer_request(profile, %{})
      errors = errors_on(changeset)
      assert "can't be blank" in errors.title
      assert "can't be blank" in errors.body
    end
  end

  describe "praying" do
    test "supporter can pray once for a visible open request", %{
      profile: profile,
      supporter: supporter
    } do
      pr = prayer_request_fixture(profile)

      refute Prayers.prayed?(supporter, pr)
      {:ok, _} = Prayers.add_prayer(supporter, pr)
      assert Prayers.prayed?(supporter, pr)
      assert Prayers.prayer_count(pr) == 1

      # duplicate prayer fails the unique constraint
      {:error, _} = Prayers.add_prayer(supporter, pr)
    end

    test "remove_prayer removes the action", %{profile: profile, supporter: supporter} do
      pr = prayer_request_fixture(profile)
      {:ok, _} = Prayers.add_prayer(supporter, pr)

      assert :ok = Prayers.remove_prayer(supporter, pr)
      refute Prayers.prayed?(supporter, pr)
      assert :not_prayed = Prayers.remove_prayer(supporter, pr)
    end
  end

  describe "visibility" do
    test "public request from approved public missionary is visible to guests", %{
      profile: profile
    } do
      pr = prayer_request_fixture(profile) |> Sendfire.Repo.preload(missionary_profile: :user)
      assert PrayerRequest.visible_to?(pr, nil)
    end

    test "private request is not visible to guests or supporters", %{
      profile: profile,
      supporter: supporter
    } do
      pr =
        prayer_request_fixture(profile, %{visibility: "private"})
        |> Sendfire.Repo.preload(missionary_profile: :user)

      refute PrayerRequest.visible_to?(pr, nil)
      refute PrayerRequest.visible_to?(pr, supporter)
    end

    test "followers-only request visible only to followers", %{
      profile: profile,
      supporter: supporter
    } do
      pr =
        prayer_request_fixture(profile, %{visibility: "followers"})
        |> Sendfire.Repo.preload(missionary_profile: :user)

      refute PrayerRequest.visible_to?(pr, supporter)

      {:ok, _} = Sendfire.Social.follow_profile(supporter, profile)
      assert PrayerRequest.visible_to?(pr, supporter)
    end

    test "owner and admin always see their requests", %{
      profile: profile,
      missionary: missionary
    } do
      admin = admin_fixture()

      pr =
        prayer_request_fixture(profile, %{visibility: "private"})
        |> Sendfire.Repo.preload(missionary_profile: :user)

      assert PrayerRequest.visible_to?(pr, missionary)
      assert PrayerRequest.visible_to?(pr, admin)
    end

    test "list_prayer_requests only returns visible requests", %{
      profile: profile,
      supporter: supporter
    } do
      prayer_request_fixture(profile, %{title: "Public one"})
      prayer_request_fixture(profile, %{title: "Private one", visibility: "private"})

      %{entries: entries} = Prayers.list_prayer_requests(supporter)
      titles = Enum.map(entries, & &1.title)

      assert "Public one" in titles
      refute "Private one" in titles
    end
  end

  describe "answered/reopen" do
    test "mark_answered only works on open requests", %{profile: profile} do
      pr = prayer_request_fixture(profile)

      {:ok, pr} = Prayers.mark_answered(pr)
      assert pr.status == 1
      assert pr.answered_at

      assert {:error, :not_open} = Prayers.mark_answered(pr)
    end

    test "reopen resets status and answered_at", %{profile: profile} do
      pr = prayer_request_fixture(profile, %{status: 1, answered_at: DateTime.utc_now(:second)})

      {:ok, pr} = Prayers.reopen(pr)
      assert pr.status == 0
      assert pr.answered_at == nil

      assert {:error, :already_open} = Prayers.reopen(pr)
    end
  end
end
