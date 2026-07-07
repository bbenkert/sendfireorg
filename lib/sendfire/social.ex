defmodule Sendfire.Social do
  @moduledoc """
  The Social context: following missionaries.
  """

  import Ecto.Query, warn: false

  alias Sendfire.Accounts.User
  alias Sendfire.Missions.MissionaryProfile
  alias Sendfire.Repo
  alias Sendfire.Social.Follow

  @profile_type "App\\Models\\MissionaryProfile"

  @doc "The polymorphic type string used for missionary profile follows."
  def profile_type, do: @profile_type

  def following?(nil, _profile), do: false

  def following?(%User{} = user, %MissionaryProfile{} = profile) do
    Repo.exists?(
      from(f in Follow,
        where:
          f.user_id == ^user.id and f.followable_type == ^@profile_type and
            f.followable_id == ^profile.id
      )
    )
  end

  def get_follow(%User{} = user, %MissionaryProfile{} = profile) do
    Repo.one(
      from(f in Follow,
        where:
          f.user_id == ^user.id and f.followable_type == ^@profile_type and
            f.followable_id == ^profile.id
      )
    )
  end

  def follow_profile(%User{} = user, %MissionaryProfile{} = profile) do
    %Follow{}
    |> Follow.changeset(%{
      user_id: user.id,
      followable_type: @profile_type,
      followable_id: profile.id,
      notifications_enabled: true
    })
    |> Repo.insert()
  end

  def unfollow_profile(%User{} = user, %MissionaryProfile{} = profile) do
    case get_follow(user, profile) do
      nil -> {:error, :not_following}
      follow -> Repo.delete(follow)
    end
  end

  def toggle_notifications(%Follow{} = follow) do
    follow
    |> Ecto.Changeset.change(notifications_enabled: !follow.notifications_enabled)
    |> Repo.update()
  end

  def followers_count(%MissionaryProfile{} = profile) do
    Repo.aggregate(
      from(f in Follow,
        where: f.followable_type == ^@profile_type and f.followable_id == ^profile.id
      ),
      :count
    )
  end

  @doc "IDs of missionary profiles the user follows."
  def followed_profile_ids(nil), do: []

  def followed_profile_ids(%User{} = user) do
    Repo.all(
      from(f in Follow,
        where: f.user_id == ^user.id and f.followable_type == ^@profile_type,
        select: f.followable_id
      )
    )
  end

  @doc "Follows for a user with the associated profiles preloaded."
  def followed_profiles(%User{} = user) do
    profile_ids = followed_profile_ids(user)

    Repo.all(
      from(p in MissionaryProfile,
        where: p.id in ^profile_ids,
        preload: [:user, :organization]
      )
    )
  end

  @doc "Users following the given profile."
  def followers(%MissionaryProfile{} = profile) do
    Repo.all(
      from(u in User,
        join: f in Follow,
        on: f.user_id == u.id,
        where: f.followable_type == ^@profile_type and f.followable_id == ^profile.id,
        order_by: [desc: f.inserted_at],
        preload: [:missionary_profile]
      )
    )
  end

  @doc "Follows (with users) for the given profile, for notification fan-out."
  def follows_with_notifications(%MissionaryProfile{} = profile) do
    Repo.all(
      from(f in Follow,
        where:
          f.followable_type == ^@profile_type and f.followable_id == ^profile.id and
            f.notifications_enabled == true,
        preload: [:user]
      )
    )
  end

  @doc "Follow records (with :user preloaded) for the given profile."
  def follows_for_profile(%MissionaryProfile{} = profile) do
    Repo.all(
      from(f in Follow,
        where: f.followable_type == ^@profile_type and f.followable_id == ^profile.id,
        order_by: [desc: f.inserted_at],
        preload: [:user]
      )
    )
  end

  @doc "Total follows across all profiles."
  def count_follows do
    Repo.aggregate(Follow, :count)
  end

  @doc "Recent follows with user preloaded."
  def recent_follows(limit \\ 5) do
    Repo.all(
      from(f in Follow,
        order_by: [desc: f.inserted_at],
        limit: ^limit,
        preload: [:user]
      )
    )
  end

  @doc "Most-followed visible profiles the user does not already follow."
  def recommended_profiles(%User{} = user, exclude_user_ids, limit \\ 8) do
    approved = User.status_value(:approved)
    exclude = [user.id | exclude_user_ids]

    profiles =
      Repo.all(
        from(p in MissionaryProfile,
          join: u in User,
          on: u.id == p.user_id,
          left_join: f in Follow,
          on: f.followable_type == ^@profile_type and f.followable_id == p.id,
          where: u.status == ^approved and p.user_id not in ^exclude,
          group_by: p.id,
          order_by: [desc: count(f.id)],
          limit: ^limit,
          select: p
        )
      )

    profiles
    |> Repo.preload([:user, :organization])
    |> Enum.filter(&MissionaryProfile.visible_to?(&1, user))
  end

  def following_count(%User{} = user) do
    Repo.aggregate(
      from(f in Follow, where: f.user_id == ^user.id and f.followable_type == ^@profile_type),
      :count
    )
  end
end
