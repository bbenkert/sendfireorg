defmodule Sendfire.AccountsFixtures do
  @moduledoc """
  Test helpers for creating entities across the Sendfire contexts.
  """

  alias Sendfire.Accounts
  alias Sendfire.Accounts.Organization
  alias Sendfire.Accounts.Scope
  alias Sendfire.Accounts.User
  alias Sendfire.Missions.MissionaryProfile
  alias Sendfire.Prayers.PrayerRequest
  alias Sendfire.Repo

  def unique_user_email, do: "user#{System.unique_integer([:positive])}@example.com"
  def valid_user_password, do: "password"

  def valid_user_attributes(attrs \\ %{}) do
    Enum.into(attrs, %{
      "name" => "Test User",
      "email" => unique_user_email(),
      "password" => valid_user_password(),
      "password_confirmation" => valid_user_password(),
      "role" => 0
    })
  end

  @doc "A registered (unverified, pending) user."
  def unconfirmed_user_fixture(attrs \\ %{}) do
    {:ok, user} =
      attrs
      |> Map.new(fn {k, v} -> {to_string(k), v} end)
      |> valid_user_attributes()
      |> Accounts.register_user()

    user
  end

  @doc "A confirmed user. Supporters become approved on confirm (like Laravel)."
  def user_fixture(attrs \\ %{}) do
    user = unconfirmed_user_fixture(attrs)
    {:ok, user} = Accounts.confirm_user!(user)
    user
  end

  def supporter_fixture(attrs \\ %{}), do: user_fixture(Map.new(attrs) |> Map.put("role", 0))

  def missionary_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)
    {status, attrs} = Map.pop(attrs, "status", User.status_value(:approved))

    user = user_fixture(Map.put(attrs, "role", 1))
    {:ok, user} = Accounts.update_user_status(user, status)
    user
  end

  def admin_fixture(attrs \\ %{}) do
    user = user_fixture(attrs)

    user
    |> Ecto.Changeset.change(role: User.role_value(:admin), status: User.status_value(:approved))
    |> Repo.update!()
  end

  def organization_admin_fixture(attrs \\ %{}) do
    user = user_fixture(attrs)

    user
    |> Ecto.Changeset.change(
      role: User.role_value(:organization_admin),
      status: User.status_value(:approved)
    )
    |> Repo.update!()
  end

  def organization_fixture(attrs \\ %{}) do
    n = System.unique_integer([:positive])

    defaults = %{
      name: "Test Organization #{n}",
      slug: "test-organization-#{n}",
      status: "approved",
      settings: %{}
    }

    struct(Organization, Map.merge(defaults, Map.new(attrs))) |> Repo.insert!()
  end

  def missionary_profile_fixture(user, attrs \\ %{}) do
    defaults = %{
      user_id: user.id,
      bio: "Serving on the mission field.",
      ministry_focus: "evangelism",
      country: "Kenya",
      city: "Nairobi",
      accepting_messages: true,
      safety_mode: 0,
      safety_options: %{},
      slug: "profile-#{user.id}",
      organization_verification_status: "none"
    }

    struct(MissionaryProfile, Map.merge(defaults, Map.new(attrs))) |> Repo.insert!()
  end

  def prayer_request_fixture(profile, attrs \\ %{}) do
    defaults = %{
      missionary_profile_id: profile.id,
      title: "Pray for safe travels",
      body: "Please pray for our upcoming journey.",
      status: 0,
      urgency: 0,
      visibility: "public",
      published_at: DateTime.utc_now(:second)
    }

    struct(PrayerRequest, Map.merge(defaults, Map.new(attrs))) |> Repo.insert!()
  end

  def user_scope_fixture do
    user = user_fixture()
    user_scope_fixture(user)
  end

  def user_scope_fixture(user) do
    Scope.for_user(user)
  end

  def set_password(user) do
    {:ok, {user, _expired_tokens}} =
      Accounts.update_user_password(user, %{"password" => valid_user_password()})

    user
  end

  def extract_user_token(fun) do
    {:ok, captured_email} = fun.(&"[TOKEN]#{&1}[TOKEN]")
    [_, token | _] = String.split(captured_email.text_body, "[TOKEN]")
    token
  end
end
