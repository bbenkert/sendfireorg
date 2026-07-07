defmodule SendfireWeb.DashboardControllerTest do
  use SendfireWeb.ConnCase, async: false

  import Sendfire.AccountsFixtures

  test "supporter dashboard renders after following missionaries with updates", %{conn: conn} do
    supporter = supporter_fixture()

    for i <- 1..3 do
      org = organization_fixture()
      missionary = missionary_fixture(%{"name" => "Followed Missionary #{i}"})
      profile = missionary_profile_fixture(missionary, %{organization_id: org.id})

      {:ok, _} = Sendfire.Social.follow_profile(supporter, profile)
      prayer_request_fixture(profile)

      {:ok, _} =
        Sendfire.Missions.create_update(missionary, %{
          "title" => "Update from missionary #{i}",
          "content" => "Things are going well on the field.",
          "status" => 1,
          "visibility" => 0
        })
    end

    conn = conn |> log_in_user(supporter) |> get(~p"/dashboard/supporter")

    response = html_response(conn, 200)
    assert response =~ "Update from missionary 1"
    assert response =~ "Followed Missionary 1"
  end
end
