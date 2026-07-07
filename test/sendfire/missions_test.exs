defmodule Sendfire.MissionsTest do
  use Sendfire.DataCase, async: false

  import Sendfire.AccountsFixtures

  alias Sendfire.Missions
  alias Sendfire.Missions.MissionaryProfile

  describe "ensure_profile_for/2" do
    test "creates a locked-down profile for new missionaries (Laravel ensureFor)" do
      user = missionary_fixture()

      profile = Missions.ensure_profile_for(user, nil)

      assert profile.user_id == user.id
      refute profile.accepting_messages
      assert profile.safety_mode == MissionaryProfile.safety_mode_limited()
      assert profile.organization_verification_status == "none"
    end

    test "sets pending verification when registering with an organization" do
      org = organization_fixture()
      user = missionary_fixture()

      profile = Missions.ensure_profile_for(user, org.id)

      assert profile.organization_id == org.id
      assert profile.organization_verification_status == "pending"
    end

    test "changing organization resets verification" do
      org1 = organization_fixture()
      org2 = organization_fixture()
      user = missionary_fixture()

      Missions.ensure_profile_for(user, org1.id)
      profile = Missions.ensure_profile_for(user, org2.id)

      assert profile.organization_id == org2.id
      assert profile.organization_verification_status == "pending"
      assert profile.organization_verified_at == nil
    end
  end

  describe "profile visibility (safety modes)" do
    setup do
      missionary = missionary_fixture()
      %{missionary: missionary}
    end

    test "public profiles are visible to guests", %{missionary: missionary} do
      profile = missionary_profile_fixture(missionary, %{safety_mode: 0})
      profile = %{profile | user: missionary}

      assert MissionaryProfile.visible_to?(profile, nil)
    end

    test "limited profiles require a supporter/admin/owner viewer", %{missionary: missionary} do
      profile = missionary_profile_fixture(missionary, %{safety_mode: 1})
      profile = %{profile | user: missionary}

      refute MissionaryProfile.visible_to?(profile, nil)
      assert MissionaryProfile.visible_to?(profile, supporter_fixture())
      assert MissionaryProfile.visible_to?(profile, admin_fixture())
      assert MissionaryProfile.visible_to?(profile, missionary)
    end

    test "private profiles only visible to admin and owner", %{missionary: missionary} do
      profile = missionary_profile_fixture(missionary, %{safety_mode: 2})
      profile = %{profile | user: missionary}

      refute MissionaryProfile.visible_to?(profile, supporter_fixture())
      assert MissionaryProfile.visible_to?(profile, admin_fixture())
      assert MissionaryProfile.visible_to?(profile, missionary)
    end

    test "unapproved missionary profiles are never publicly visible" do
      pending = missionary_fixture(%{"status" => 0})
      profile = missionary_profile_fixture(pending, %{safety_mode: 0})
      profile = %{profile | user: pending}

      refute MissionaryProfile.visible_to?(profile, nil)
      refute MissionaryProfile.visible_to?(profile, supporter_fixture())
    end
  end

  describe "display name / sensitive flag" do
    test "uses pseudonym when sensitive" do
      user = missionary_fixture()

      profile =
        missionary_profile_fixture(user, %{sensitive_flag: true, pseudonym: "Worker in Asia"})

      profile = %{profile | user: user}

      assert MissionaryProfile.display_name(profile) == "Worker in Asia"
    end

    test "falls back to Anonymous Missionary when sensitive without pseudonym" do
      user = missionary_fixture()
      profile = missionary_profile_fixture(user, %{sensitive_flag: true})
      profile = %{profile | user: user}

      assert MissionaryProfile.display_name(profile) == "Anonymous Missionary"
    end

    test "sensitive location shows public region" do
      user = missionary_fixture()

      profile =
        missionary_profile_fixture(user, %{sensitive_flag: true, public_region: "East Africa"})

      assert MissionaryProfile.location_display_for(profile) == "East Africa"
    end

    test "limited mode shows country only" do
      user = missionary_fixture()
      profile = missionary_profile_fixture(user, %{safety_mode: 1})

      assert MissionaryProfile.location_display_for(profile) == "Kenya"
    end
  end

  describe "missionary updates" do
    test "publishing sets published_at" do
      user = missionary_fixture()

      {:ok, update} =
        Missions.create_update(user, %{
          "title" => "My Update",
          "content" => "Great things happening",
          "status" => 1,
          "visibility" => 0
        })

      assert update.published_at
    end

    test "drafts have no published_at" do
      user = missionary_fixture()

      {:ok, update} =
        Missions.create_update(user, %{
          "title" => "Draft Update",
          "content" => "WIP",
          "status" => 0,
          "visibility" => 0
        })

      assert update.published_at == nil
    end
  end

  describe "list_missionaries/1" do
    test "only includes verified missionaries with profiles" do
      visible = missionary_fixture()
      missionary_profile_fixture(visible)

      # missionary without profile
      missionary_fixture()

      # unverified missionary with profile
      unverified = unconfirmed_user_fixture(%{"role" => 1})
      missionary_profile_fixture(unverified)

      %{entries: entries} = Missions.list_missionaries()
      ids = Enum.map(entries, & &1.id)

      assert visible.id in ids
      refute unverified.id in ids
      assert length(entries) == 1
    end

    test "filters by country" do
      m1 = missionary_fixture()
      missionary_profile_fixture(m1, %{country: "Kenya"})
      m2 = missionary_fixture()
      missionary_profile_fixture(m2, %{country: "Brazil"})

      %{entries: entries} = Missions.list_missionaries(%{"country" => "Brazil"})
      assert [%{id: id}] = entries
      assert id == m2.id
    end
  end
end
