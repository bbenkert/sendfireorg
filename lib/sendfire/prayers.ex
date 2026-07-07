defmodule Sendfire.Prayers do
  @moduledoc """
  The Prayers context: prayer requests and prayer actions.
  """

  import Ecto.Query, warn: false

  alias Sendfire.Accounts.Organization
  alias Sendfire.Accounts.User
  alias Sendfire.Missions.MissionaryProfile
  alias Sendfire.Prayers.PrayerAction
  alias Sendfire.Prayers.PrayerRequest
  alias Sendfire.Repo
  alias Sendfire.Social.Follow

  @urgency_map %{"low" => 0, "medium" => 1, "high" => 2}
  @status_map %{"open" => 0, "answered" => 1, "closed" => 2}

  def urgency_map, do: @urgency_map
  def status_map, do: @status_map

  def get_prayer_request!(id) do
    Repo.get!(PrayerRequest, id)
    |> Repo.preload(missionary_profile: [:user, :organization])
  end

  def get_prayer_request(id) do
    case Repo.get(PrayerRequest, id) do
      nil -> nil
      pr -> Repo.preload(pr, missionary_profile: [:user, :organization])
    end
  end

  def change_prayer_request(%PrayerRequest{} = pr, attrs \\ %{}) do
    PrayerRequest.changeset(pr, attrs)
  end

  @doc """
  Create a prayer request for a missionary profile from form params
  (title, content -> body, urgency low/medium/high, tags comma-separated).
  """
  def create_prayer_request(%MissionaryProfile{} = profile, params) do
    attrs = %{
      "title" => params["title"],
      "body" => params["content"],
      "urgency" => @urgency_map[params["urgency"]] || 0,
      "status" => PrayerRequest.status_open(),
      "tags" => parse_tags(params["tags"]),
      "missionary_profile_id" => profile.id,
      "published_at" => DateTime.utc_now(:second)
    }

    %PrayerRequest{}
    |> PrayerRequest.changeset(attrs)
    |> Ecto.Changeset.validate_required([:body])
    |> Repo.insert()
  end

  def update_prayer_request(%PrayerRequest{} = pr, params) do
    attrs = %{
      "title" => params["title"],
      "body" => params["content"],
      "urgency" => @urgency_map[params["urgency"]] || 0,
      "status" => @status_map[params["status"]] || 0,
      "tags" => parse_tags(params["tags"])
    }

    pr
    |> PrayerRequest.changeset(attrs)
    |> Ecto.Changeset.validate_required([:body])
    |> maybe_put_published_at()
    |> Repo.update()
  end

  defp maybe_put_published_at(changeset) do
    status = Ecto.Changeset.get_field(changeset, :status)
    published_at = Ecto.Changeset.get_field(changeset, :published_at)

    if status == PrayerRequest.status_open() and is_nil(published_at) do
      Ecto.Changeset.put_change(changeset, :published_at, DateTime.utc_now(:second))
    else
      changeset
    end
  end

  defp parse_tags(nil), do: nil
  defp parse_tags(""), do: nil

  defp parse_tags(value) when is_binary(value) do
    case PrayerRequest.parse_tag_list(value) do
      [] -> nil
      tags -> tags
    end
  end

  def delete_prayer_request(%PrayerRequest{} = pr), do: Repo.delete(pr)

  def mark_answered(%PrayerRequest{status: 0} = pr) do
    pr
    |> Ecto.Changeset.change(
      status: PrayerRequest.status_answered(),
      answered_at: DateTime.utc_now(:second)
    )
    |> Repo.update()
  end

  def mark_answered(_pr), do: {:error, :not_open}

  def reopen(%PrayerRequest{status: 0}), do: {:error, :already_open}

  def reopen(%PrayerRequest{} = pr) do
    pr
    |> Ecto.Changeset.change(
      status: PrayerRequest.status_open(),
      answered_at: nil,
      published_at: DateTime.utc_now(:second)
    )
    |> Repo.update()
  end

  ## Prayer actions

  def prayed?(nil, _pr), do: false

  def prayed?(%User{} = user, %PrayerRequest{} = pr) do
    Repo.exists?(
      from(a in PrayerAction, where: a.user_id == ^user.id and a.prayer_request_id == ^pr.id)
    )
  end

  def add_prayer(%User{} = user, %PrayerRequest{} = pr) do
    %PrayerAction{}
    |> PrayerAction.changeset(%{user_id: user.id, prayer_request_id: pr.id})
    |> Repo.insert()
  end

  def remove_prayer(%User{} = user, %PrayerRequest{} = pr) do
    {count, _} =
      Repo.delete_all(
        from(a in PrayerAction, where: a.user_id == ^user.id and a.prayer_request_id == ^pr.id)
      )

    if count > 0, do: :ok, else: :not_prayed
  end

  def prayer_count(%PrayerRequest{} = pr) do
    Repo.aggregate(from(a in PrayerAction, where: a.prayer_request_id == ^pr.id), :count)
  end

  def recent_prayer_actions(%PrayerRequest{} = pr, limit \\ 10) do
    Repo.all(
      from(a in PrayerAction,
        where: a.prayer_request_id == ^pr.id,
        order_by: [desc: a.inserted_at],
        limit: ^limit,
        preload: [:user]
      )
    )
  end

  def list_prayer_warriors(%PrayerRequest{} = pr, page \\ 1, per_page \\ 20) do
    query =
      from(a in PrayerAction,
        where: a.prayer_request_id == ^pr.id,
        order_by: [desc: a.inserted_at],
        preload: [user: [:missionary_profile]]
      )

    paginate(query, page, per_page)
  end

  ## Prayer request listing (public index)

  @doc """
  List prayer requests visible to the given user, mirroring the Laravel
  PrayerRequestController@index query. Options: "search", "urgency",
  "status", "tag", "country", "organization", "page".
  """
  def list_prayer_requests(user, opts \\ %{}) do
    page = to_int(opts["page"] || 1)
    per_page = 20

    query =
      visible_to_query(user)
      |> apply_pr_filters(opts)
      |> order_by(
        [pr],
        asc:
          fragment("CASE WHEN ? = 0 THEN 0 WHEN ? = 1 THEN 1 ELSE 2 END", pr.status, pr.status),
        desc: pr.published_at
      )
      |> preload(missionary_profile: [:user, :organization])

    paginate(query, page, per_page)
  end

  @doc "Base query restricting prayer requests to those visible to the user."
  def visible_to_query(user) do
    base = from(pr in PrayerRequest, as: :prayer_request)

    cond do
      user != nil and User.admin?(user) ->
        base

      user == nil ->
        from(pr in base,
          join: p in MissionaryProfile,
          on: p.id == pr.missionary_profile_id,
          join: u in User,
          on: u.id == p.user_id,
          where: p.safety_mode == 0 and u.status == 1,
          where: pr.visibility == "public"
        )

      true ->
        profile_type = Sendfire.Social.profile_type()

        from(pr in base,
          join: p in MissionaryProfile,
          on: p.id == pr.missionary_profile_id,
          join: u in User,
          on: u.id == p.user_id,
          where: u.status == 1 or p.user_id == ^user.id,
          where:
            p.safety_mode == 0 or p.user_id == ^user.id or
              (p.safety_mode == 1 and
                 exists(
                   from(f in Follow,
                     where:
                       f.user_id == ^user.id and f.followable_type == ^profile_type and
                         f.followable_id == parent_as(:prayer_request).missionary_profile_id
                   )
                 )),
          where:
            pr.visibility == "public" or p.user_id == ^user.id or
              (pr.visibility == "followers" and
                 exists(
                   from(f in Follow,
                     where:
                       f.user_id == ^user.id and f.followable_type == ^profile_type and
                         f.followable_id == parent_as(:prayer_request).missionary_profile_id
                   )
                 ))
        )
    end
  end

  defp apply_pr_filters(query, opts) do
    query
    |> filter_by(opts, "search", fn q, v ->
      term = "%#{v}%"
      from(pr in q, where: like(pr.title, ^term) or like(pr.body, ^term))
    end)
    |> filter_by(opts, "urgency", fn q, v ->
      case @urgency_map[v] do
        nil -> q
        urgency -> from(pr in q, where: pr.urgency == ^urgency)
      end
    end)
    |> filter_by(opts, "status", fn q, v ->
      case @status_map[v] do
        nil -> q
        st -> from(pr in q, where: pr.status == ^st)
      end
    end)
    |> filter_by(opts, "tag", fn q, v ->
      term = "%\"#{v}\"%"
      from(pr in q, where: like(type(pr.tags, :string), ^term))
    end)
    |> filter_by(opts, "country", fn q, v ->
      from(pr in q,
        join: mp in MissionaryProfile,
        on: mp.id == pr.missionary_profile_id,
        where: mp.country == ^v
      )
    end)
    |> filter_by(opts, "organization", fn q, v ->
      case Integer.parse(to_string(v)) do
        {org_id, _} ->
          from(pr in q,
            join: mp in MissionaryProfile,
            on: mp.id == pr.missionary_profile_id,
            where: mp.organization_id == ^org_id
          )

        _ ->
          q
      end
    end)
  end

  defp filter_by(query, opts, key, fun) do
    case opts[key] do
      nil -> query
      "" -> query
      value -> fun.(query, value)
    end
  end

  @doc "Filter options for the prayer requests index."
  def prayer_filter_options do
    approved = User.status_value(:approved)

    countries =
      Repo.all(
        from(p in MissionaryProfile,
          join: u in User,
          on: u.id == p.user_id,
          where: u.status == ^approved and p.safety_mode == 0,
          where: not is_nil(p.country) and p.country != "",
          distinct: true,
          select: p.country,
          order_by: p.country
        )
      )

    organizations =
      Repo.all(
        from(o in Organization,
          join: p in MissionaryProfile,
          on: p.organization_id == o.id,
          join: u in User,
          on: u.id == p.user_id,
          where: u.status == ^approved and p.safety_mode == 0,
          distinct: true,
          order_by: o.name
        )
      )

    %{countries: countries, organizations: organizations}
  end

  @doc "Top tags among prayer requests visible to the user."
  def popular_tags(user, limit \\ 10) do
    visible_to_query(user)
    |> where([pr], not is_nil(pr.tags))
    |> select([pr], pr.tags)
    |> Repo.all()
    |> List.flatten()
    |> Enum.frequencies()
    |> Enum.sort_by(fn {_tag, count} -> -count end)
    |> Enum.take(limit)
    |> Enum.map(fn {tag, _} -> tag end)
  end

  @doc "Prayer requests belonging to a missionary profile."
  def list_profile_prayer_requests(%MissionaryProfile{} = profile) do
    Repo.all(
      from(pr in PrayerRequest,
        where: pr.missionary_profile_id == ^profile.id,
        order_by: [desc: pr.inserted_at]
      )
    )
  end

  @doc "Open, viewer-visible prayer requests for the missionary public page."
  def list_open_profile_prayer_requests(%MissionaryProfile{} = profile, viewer, limit \\ 5) do
    visible_to_query(viewer)
    |> where([pr], pr.missionary_profile_id == ^profile.id and pr.status == 0)
    |> order_by([pr], desc: pr.inserted_at)
    |> limit(^limit)
    |> preload(missionary_profile: [:user])
    |> Repo.all()
  end

  def count_open_profile_prayer_requests(%MissionaryProfile{} = profile, viewer) do
    visible_to_query(viewer)
    |> where([pr], pr.missionary_profile_id == ^profile.id and pr.status == 0)
    |> exclude(:order_by)
    |> Repo.aggregate(:count)
  end

  @doc "Count of prayer actions given by a user."
  def user_prayer_count(%User{} = user) do
    Repo.aggregate(from(a in PrayerAction, where: a.user_id == ^user.id), :count)
  end

  @doc "Recent prayer actions by a user, with prayer request preloaded."
  def recent_user_prayer_actions(%User{} = user, limit \\ 5) do
    Repo.all(
      from(a in PrayerAction,
        where: a.user_id == ^user.id,
        order_by: [desc: a.inserted_at],
        limit: ^limit,
        preload: [prayer_request: [missionary_profile: [:user]]]
      )
    )
  end

  @doc "Total prayers received across a profile's requests."
  def profile_prayers_received(%MissionaryProfile{} = profile) do
    Repo.aggregate(
      from(a in PrayerAction,
        join: pr in PrayerRequest,
        on: pr.id == a.prayer_request_id,
        where: pr.missionary_profile_id == ^profile.id
      ),
      :count
    )
  end

  @doc "Open prayer requests from the given missionary profiles (supporter dashboard)."
  def list_open_for_profiles(profile_ids, limit \\ 12) when is_list(profile_ids) do
    Repo.all(
      from(pr in PrayerRequest,
        where: pr.missionary_profile_id in ^profile_ids and pr.status == 0,
        order_by: [desc: pr.published_at, desc: pr.inserted_at],
        limit: ^limit,
        preload: [missionary_profile: [:user, :organization]]
      )
    )
  end

  def count_open_for_profiles(profile_ids) when is_list(profile_ids) do
    Repo.aggregate(
      from(pr in PrayerRequest,
        where: pr.missionary_profile_id in ^profile_ids and pr.status == 0
      ),
      :count
    )
  end

  ## Admin

  def admin_list_prayer_requests(opts \\ %{}) do
    page = to_int(opts["page"] || 1)
    per_page = 50

    query =
      from(pr in PrayerRequest,
        order_by: [desc: pr.inserted_at],
        preload: [missionary_profile: [:user]]
      )

    query =
      case parse_intval(opts["status"]) do
        nil -> query
        st -> from(pr in query, where: pr.status == ^st)
      end

    query =
      case parse_intval(opts["urgency"]) do
        nil -> query
        u -> from(pr in query, where: pr.urgency == ^u)
      end

    query =
      case opts["visibility"] do
        nil -> query
        "" -> query
        v -> from(pr in query, where: pr.visibility == ^v)
      end

    query =
      case opts["search"] do
        nil ->
          query

        "" ->
          query

        search ->
          term = "%#{search}%"
          from(pr in query, where: like(pr.title, ^term) or like(pr.body, ^term))
      end

    paginate(query, page, per_page)
  end

  def count_prayer_requests, do: Repo.aggregate(PrayerRequest, :count)

  def count_prayer_requests_by_status(status) do
    Repo.aggregate(from(pr in PrayerRequest, where: pr.status == ^status), :count)
  end

  def count_urgent_prayer_requests do
    Repo.aggregate(from(pr in PrayerRequest, where: pr.urgency == 2), :count)
  end

  def count_prayer_actions, do: Repo.aggregate(PrayerAction, :count)

  def count_engaged_users do
    Repo.one(from(a in PrayerAction, select: count(a.user_id, :distinct)))
  end

  def recent_prayer_requests_admin(limit \\ 5) do
    Repo.all(
      from(pr in PrayerRequest,
        order_by: [desc: pr.inserted_at],
        limit: ^limit,
        preload: [missionary_profile: [:user]]
      )
    )
  end

  def most_prayed_requests(limit \\ 5) do
    prs =
      Repo.all(
        from(pr in PrayerRequest,
          left_join: a in PrayerAction,
          on: a.prayer_request_id == pr.id,
          group_by: pr.id,
          order_by: [desc: count(a.id)],
          limit: ^limit,
          select: pr
        )
      )

    Repo.preload(prs, missionary_profile: [:user])
  end

  defp parse_intval(nil), do: nil
  defp parse_intval(""), do: nil

  defp parse_intval(v) when is_binary(v) do
    case Integer.parse(v) do
      {n, _} -> n
      _ -> nil
    end
  end

  defp parse_intval(v) when is_integer(v), do: v

  defp paginate(query, page, per_page) do
    page = to_int(page)

    total =
      query
      |> exclude(:order_by)
      |> exclude(:preload)
      |> exclude(:select)
      |> Repo.aggregate(:count)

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

  defp to_int(value) when is_integer(value), do: max(value, 1)

  defp to_int(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} when n >= 1 -> n
      _ -> 1
    end
  end

  defp to_int(_), do: 1
end
