defmodule SendfireWeb.MissionaryOnboardingController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts.User
  alias Sendfire.Missions

  def show(conn, _params) do
    user = conn.assigns.current_scope.user

    cond do
      not User.missionary?(user) ->
        conn
        |> put_status(:forbidden)
        |> put_view(html: SendfireWeb.ErrorHTML)
        |> render(:"403")

      user.confirmed_at == nil ->
        redirect(conn, to: ~p"/verify-email")

      true ->
        profile = Missions.ensure_profile_for(user, user.organization_id)
        profile = Sendfire.Repo.preload(profile, [:user, :organization])

        render(conn, :show,
          page_title: "Missionary Onboarding",
          profile: profile,
          is_awaiting_approval: User.pending?(user)
        )
    end
  end
end
