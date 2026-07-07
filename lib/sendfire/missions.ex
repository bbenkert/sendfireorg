defmodule Sendfire.Missions do
  @moduledoc """
  The Missions context: missionary profiles and updates.
  """

  import Ecto.Query, warn: false

  alias Sendfire.Accounts.Organization
  alias Sendfire.Accounts.User
  alias Sendfire.Missions.MissionaryProfile
  alias Sendfire.Missions.MissionaryUpdate
  alias Sendfire.Repo

  ## Missionary profiles

  def get_profile!(id) do
    Repo.get!(MissionaryProfile, id) |> Repo.preload([:user, :organization])
  end

  def get_profile_by_user(%User{} = user), do: get_profile_by_user_id(user.id)

  def get_profile_by_user_id(user_id) do
    MissionaryProfile
    |> Repo.get_by(user_id: user_id)
    |> case do
      nil -> nil
      profile -> Repo.preload(profile, [:user, :organization])
    end
  end

  @doc """
  Ensure a missionary profile exists for the user (mirrors Laravel
  `MissionaryProfile::ensureFor`): new profiles start with
  accepting_messages: false and limited safety mode.
  """
  def ensure_profile_for(%User{} = user, organization_id \\ nil) do
    case get_profile_by_user(user) do
      nil ->
        verification_status = if organization_id, do: "pending", else: "none"

        %MissionaryProfile{}
        |> MissionaryProfile.create_changeset(%{
          user_id: user.id,
          organization_id: organization_id,
          accepting_messages: false,
          safety_mode: MissionaryProfile.safety_mode_limited(),
          safety_options: %{},
          organization_verification_status: verification_status
        })
        |> Repo.insert!()

      profile ->
        if profile.organization_id != organization_id do
          verification_status = if organization_id, do: "pending", else: "none"

          profile
          |> Ecto.Changeset.change(
            organization_id: organization_id,
            organization_verified_at: nil,
            organization_verifier_id: nil,
            organization_verification_status: verification_status
          )
          |> Repo.update!()
        else
          profile
        end
    end
  end

  def update_profile(%MissionaryProfile{} = profile, attrs) do
    profile
    |> MissionaryProfile.changeset(attrs)
    |> Repo.update()
  end

  def change_profile(%MissionaryProfile{} = profile, attrs \\ %{}) do
    MissionaryProfile.changeset(profile, attrs)
  end

  @doc "Unique slug generation mirroring Laravel `uniqueSlugFor`."
  def unique_slug_for(name) do
    base = Organization.slugify(name || "")

    base =
      if base == "" do
        :crypto.strong_rand_bytes(6) |> Base.encode16(case: :lower)
      else
        base
      end

    find_free_slug(base, base, 1)
  end

  defp find_free_slug(base, candidate, suffix) do
    if Repo.exists?(from(p in MissionaryProfile, where: p.slug == ^candidate)) do
      find_free_slug(base, "#{base}-#{suffix}", suffix + 1)
    else
      candidate
    end
  end

  ## Missionary directory (public index)

  @doc """
  List missionary users for the public directory, mirroring the Laravel
  MissionaryController@index query: verified missionaries with a profile,
  approved or pending status, approved shown first, newest first.

  Options: :country, :organization, :ministry_focus, :safety_mode, :search,
  :page, :per_page.
  """
  def list_missionaries(opts \\ %{}) do
    page = to_int(opts["page"] || opts[:page] || 1)
    per_page = 12

    query =
      base_missionary_query()
      |> apply_missionary_filters(opts)

    total = query |> exclude(:order_by) |> exclude(:preload) |> Repo.aggregate(:count)

    entries =
      query
      |> limit(^per_page)
      |> offset(^((page - 1) * per_page))
      |> Repo.all()
      |> Repo.preload(missionary_profile: [:organization], organization: [])

    %{
      entries: entries,
      page: page,
      per_page: per_page,
      total: total,
      total_pages: max(ceil(total / per_page), 1)
    }
  end

  defp base_missionary_query do
    approved = User.status_value(:approved)
    pending = User.status_value(:pending)
    missionary = User.role_value(:missionary)

    from(u in User,
      join: p in MissionaryProfile,
      on: p.user_id == u.id,
      where:
        u.role == ^missionary and u.status in [^approved, ^pending] and
          not is_nil(u.confirmed_at),
      order_by: [asc: fragment("CASE WHEN ? = ? THEN 0 ELSE 1 END", u.status, ^approved)],
      order_by: [desc: u.inserted_at]
    )
  end

  defp apply_missionary_filters(query, opts) do
    query
    |> filter_by(opts, "country", fn q, v ->
      from([u, p] in q, where: p.country == ^v)
    end)
    |> filter_by(opts, "organization", fn q, v ->
      from([u, p] in q,
        join: o in Organization,
        on: o.id == u.organization_id,
        where: o.name == ^v
      )
    end)
    |> filter_by(opts, "ministry_focus", fn q, v ->
      from([u, p] in q, where: p.ministry_focus == ^v)
    end)
    |> filter_by(opts, "safety_mode", fn q, v ->
      case v do
        "public" -> from([u, p] in q, where: p.safety_mode == 0)
        "limited" -> from([u, p] in q, where: p.safety_mode == 1)
        "private" -> from([u, p] in q, where: p.safety_mode == 2)
        _ -> q
      end
    end)
    |> filter_by(opts, "search", fn q, v ->
      term = "%#{v}%"

      from([u, p] in q,
        left_join: o in Organization,
        on: o.id == u.organization_id,
        where:
          like(u.name, ^term) or like(p.bio, ^term) or like(p.ministry_focus, ^term) or
            like(o.name, ^term)
      )
    end)
  end

  defp filter_by(query, opts, key, fun) do
    case opts[key] || opts[String.to_existing_atom(key)] do
      nil -> query
      "" -> query
      value -> fun.(query, value)
    end
  end

  @doc "Distinct filter options for the missionary directory."
  def missionary_filter_options do
    approved = User.status_value(:approved)
    pending = User.status_value(:pending)
    missionary = User.role_value(:missionary)

    countries =
      Repo.all(
        from(p in MissionaryProfile,
          join: u in User,
          on: u.id == p.user_id,
          where: u.status in [^approved, ^pending] and not is_nil(u.confirmed_at),
          where: not is_nil(p.country) and p.country != "",
          distinct: true,
          select: p.country
        )
      )

    organizations =
      Repo.all(
        from(o in Organization,
          join: u in User,
          on: u.organization_id == o.id,
          where:
            u.role == ^missionary and u.status in [^approved, ^pending] and
              not is_nil(u.confirmed_at),
          distinct: true,
          select: o.name
        )
      )

    ministry_focuses =
      Repo.all(
        from(p in MissionaryProfile,
          join: u in User,
          on: u.id == p.user_id,
          where: u.status in [^approved, ^pending] and not is_nil(u.confirmed_at),
          where: not is_nil(p.ministry_focus) and p.ministry_focus != "",
          distinct: true,
          select: p.ministry_focus
        )
      )

    %{countries: countries, organizations: organizations, ministry_focuses: ministry_focuses}
  end

  @doc "Fetch a verified missionary user with profile for the public show page."
  def get_missionary_user(id) do
    missionary = User.role_value(:missionary)

    user =
      Repo.one(
        from(u in User,
          where: u.id == ^id and u.role == ^missionary and not is_nil(u.confirmed_at),
          preload: [missionary_profile: [:organization], organization: []]
        )
      )

    case user do
      %User{missionary_profile: %MissionaryProfile{}} = user -> user
      _ -> nil
    end
  end

  ## Missionary updates

  def get_update!(id), do: Repo.get!(MissionaryUpdate, id) |> Repo.preload(:user)

  def change_update(%MissionaryUpdate{} = update, attrs \\ %{}) do
    MissionaryUpdate.changeset(update, attrs)
  end

  def create_update(%User{} = user, attrs) do
    attrs = Map.put(attrs, "user_id", user.id)

    %MissionaryUpdate{}
    |> MissionaryUpdate.changeset(attrs)
    |> maybe_put_published_at()
    |> Repo.insert()
  end

  def update_update(%MissionaryUpdate{} = update, attrs) do
    update
    |> MissionaryUpdate.changeset(attrs)
    |> maybe_put_published_at()
    |> Repo.update()
  end

  defp maybe_put_published_at(changeset) do
    status = Ecto.Changeset.get_field(changeset, :status)
    published_at = Ecto.Changeset.get_field(changeset, :published_at)

    if status == MissionaryUpdate.status_published() and is_nil(published_at) do
      Ecto.Changeset.put_change(changeset, :published_at, DateTime.utc_now(:second))
    else
      changeset
    end
  end

  def delete_update(%MissionaryUpdate{} = update), do: Repo.delete(update)

  @doc "Published public updates (for home page/public profile)."
  def list_public_updates(limit \\ 6) do
    Repo.all(
      from(mu in MissionaryUpdate,
        where: mu.visibility == 0,
        order_by: [desc: mu.inserted_at],
        limit: ^limit,
        preload: [user: [:missionary_profile]]
      )
    )
  end

  def count_public_updates do
    Repo.aggregate(from(mu in MissionaryUpdate, where: mu.visibility == 0), :count)
  end

  @doc "Public (published + public visibility) updates for a missionary user."
  def list_public_updates_for_user(%User{} = user, limit \\ 10) do
    published = MissionaryUpdate.status_published()

    Repo.all(
      from(mu in MissionaryUpdate,
        where: mu.user_id == ^user.id and mu.status == ^published and mu.visibility == 0,
        order_by: [desc: mu.inserted_at],
        limit: ^limit
      )
    )
  end

  def count_public_updates_for_user(%User{} = user) do
    published = MissionaryUpdate.status_published()

    Repo.aggregate(
      from(mu in MissionaryUpdate,
        where: mu.user_id == ^user.id and mu.status == ^published and mu.visibility == 0
      ),
      :count
    )
  end

  @doc "All updates belonging to a user (for the manage screen)."
  def list_updates_for_user(%User{} = user) do
    Repo.all(
      from(mu in MissionaryUpdate,
        where: mu.user_id == ^user.id,
        order_by: [desc: mu.inserted_at]
      )
    )
  end

  @doc "Recent published updates from followed missionaries (supporter feed)."
  def list_updates_from_users(user_ids, limit \\ 10) when is_list(user_ids) do
    published = MissionaryUpdate.status_published()

    Repo.all(
      from(mu in MissionaryUpdate,
        where: mu.user_id in ^user_ids and mu.status == ^published and mu.visibility == 0,
        order_by: [desc: mu.published_at],
        limit: ^limit,
        preload: [user: [missionary_profile: :organization]]
      )
    )
  end

  @doc "All updates for a missionary user, newest first, limited (dashboard)."
  def recent_updates_for_user(%User{} = user, limit \\ 10) do
    Repo.all(
      from(mu in MissionaryUpdate,
        where: mu.user_id == ^user.id,
        order_by: [desc: mu.inserted_at],
        limit: ^limit
      )
    )
  end

  def count_updates_for_user_since(%User{} = user, %DateTime{} = since) do
    Repo.aggregate(
      from(mu in MissionaryUpdate, where: mu.user_id == ^user.id and mu.inserted_at >= ^since),
      :count
    )
  end

  ## Admin

  def admin_list_profiles(opts \\ %{}) do
    page = admin_to_int(opts["page"] || 1)
    per_page = 50

    query =
      from(p in MissionaryProfile,
        order_by: [desc: p.inserted_at],
        preload: [:user, :organization]
      )

    query =
      case opts["verified"] do
        "yes" ->
          from(p in query, join: u in User, on: u.id == p.user_id, where: u.status == 1)

        "no" ->
          from(p in query, join: u in User, on: u.id == p.user_id, where: u.status == 0)

        _ ->
          query
      end

    query =
      case opts["safety_mode"] do
        nil ->
          query

        "" ->
          query

        v ->
          case Integer.parse(to_string(v)) do
            {mode, _} -> from(p in query, where: p.safety_mode == ^mode)
            _ -> query
          end
      end

    query =
      case opts["country"] do
        nil -> query
        "" -> query
        country -> from(p in query, where: p.country == ^country)
      end

    query =
      case opts["org_verified"] do
        nil -> query
        "" -> query
        v -> from(p in query, where: p.organization_verification_status == ^v)
      end

    query =
      case opts["search"] do
        nil ->
          query

        "" ->
          query

        search ->
          term = "%#{search}%"

          from(p in query,
            join: su in User,
            on: su.id == p.user_id,
            where: like(su.name, ^term) or like(p.bio, ^term) or like(p.ministry_focus, ^term)
          )
      end

    total = query |> exclude(:order_by) |> exclude(:preload) |> Repo.aggregate(:count)

    entries =
      query
      |> limit(^per_page)
      |> offset(^((page - 1) * per_page))
      |> Repo.all()

    %{
      entries: entries,
      page: page,
      per_page: per_page,
      total: total,
      total_pages: max(ceil(total / per_page), 1)
    }
  end

  def admin_profile_countries do
    Repo.all(
      from(p in MissionaryProfile,
        where: not is_nil(p.country) and p.country != "",
        distinct: true,
        select: p.country,
        order_by: p.country
      )
    )
  end

  def delete_profile(%MissionaryProfile{} = profile), do: Repo.delete(profile)

  @doc "Profiles for an organization filtered by verification status."
  def profiles_for_organization(organization_id, verification_status \\ nil) do
    query =
      from(p in MissionaryProfile,
        where: p.organization_id == ^organization_id,
        preload: [:user]
      )

    query =
      case verification_status do
        nil -> query
        status -> from(p in query, where: p.organization_verification_status == ^status)
      end

    Repo.all(query)
  end

  def verify_profile_for_organization(%MissionaryProfile{} = profile, verifier_id) do
    profile
    |> Ecto.Changeset.change(
      organization_verification_status: "verified",
      organization_verified_at: DateTime.utc_now(:second),
      organization_verifier_id: verifier_id
    )
    |> Repo.update()
  end

  def recent_profiles_for_organization(organization_id, limit \\ 5) do
    Repo.all(
      from(p in MissionaryProfile,
        where: p.organization_id == ^organization_id,
        order_by: [desc: p.inserted_at],
        limit: ^limit,
        preload: [:user]
      )
    )
  end

  def count_profiles_for_organization(organization_id) do
    Repo.aggregate(
      from(p in MissionaryProfile, where: p.organization_id == ^organization_id),
      :count
    )
  end

  defp admin_to_int(value) when is_integer(value), do: max(value, 1)

  defp admin_to_int(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} when n >= 1 -> n
      _ -> 1
    end
  end

  defp admin_to_int(_), do: 1

  ## Platform stats (home page)

  def platform_stats do
    approved = User.status_value(:approved)
    missionary = User.role_value(:missionary)
    supporter = User.role_value(:supporter)

    %{
      active_missionaries:
        Repo.aggregate(
          from(u in User, where: u.role == ^missionary and u.status == ^approved),
          :count
        ),
      countries_reached:
        Repo.one(
          from(p in MissionaryProfile,
            join: u in User,
            on: u.id == p.user_id,
            where: u.status == ^approved,
            select: count(p.country, :distinct)
          )
        ),
      total_supporters: Repo.aggregate(from(u in User, where: u.role == ^supporter), :count),
      total_updates: count_public_updates()
    }
  end

  @doc "Featured missionaries for the home page (3 approved with profiles)."
  def featured_missionaries(limit \\ 3) do
    approved = User.status_value(:approved)
    missionary = User.role_value(:missionary)

    Repo.all(
      from(u in User,
        join: p in MissionaryProfile,
        on: p.user_id == u.id,
        where: u.role == ^missionary and u.status == ^approved,
        limit: ^limit,
        preload: [missionary_profile: [:organization]]
      )
    )
  end

  defp to_int(value) when is_integer(value), do: max(value, 1)

  defp to_int(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} when n >= 1 -> n
      _ -> 1
    end
  end

  defp to_int(_), do: 1
end
