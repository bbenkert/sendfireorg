defmodule SendfireWeb.PrayerRequestController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts.User
  alias Sendfire.Missions
  alias Sendfire.Prayers
  alias Sendfire.Prayers.PrayerRequest

  def index(conn, params) do
    user = current_user(conn)

    prayer_requests = Prayers.list_prayer_requests(user, params)
    filter_options = Prayers.prayer_filter_options()
    popular_tags = Prayers.popular_tags(user)

    prayed_ids =
      if user do
        prayer_requests.entries
        |> Enum.filter(&Prayers.prayed?(user, &1))
        |> MapSet.new(& &1.id)
      else
        MapSet.new()
      end

    prayer_counts =
      Map.new(prayer_requests.entries, fn pr -> {pr.id, Prayers.prayer_count(pr)} end)

    render(conn, :index,
      page_title: "Prayer Requests",
      prayer_requests: prayer_requests,
      countries: filter_options.countries,
      organizations: filter_options.organizations,
      popular_tags: popular_tags,
      prayed_ids: prayed_ids,
      prayer_counts: prayer_counts,
      params: params
    )
  end

  def show(conn, %{"id" => id}) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    cond do
      prayer_request == nil ->
        not_found(conn)

      not PrayerRequest.visible_to?(prayer_request, user) ->
        conn
        |> put_flash(:alert, "You don't have permission to view this prayer request.")
        |> redirect(to: ~p"/prayer-requests")

      true ->
        has_prayed = Prayers.prayed?(user, prayer_request)
        recent_prayer_actions = Prayers.recent_prayer_actions(prayer_request, 10)
        prayer_count = Prayers.prayer_count(prayer_request)

        render(conn, :show,
          page_title: prayer_request.title,
          prayer_request: prayer_request,
          has_prayed: has_prayed,
          recent_prayer_actions: recent_prayer_actions,
          prayer_count: prayer_count
        )
    end
  end

  def new(conn, _params) do
    user = current_user(conn)

    case Missions.get_profile_by_user(user) do
      nil ->
        conn
        |> put_flash(:alert, "You need a missionary profile to create prayer requests.")
        |> redirect(to: ~p"/dashboard")

      _profile ->
        render(conn, :new,
          page_title: "New Prayer Request",
          prayer_request: %PrayerRequest{},
          changeset: Prayers.change_prayer_request(%PrayerRequest{}),
          old: %{}
        )
    end
  end

  def create(conn, params) do
    user = current_user(conn)

    case Missions.get_profile_by_user(user) do
      nil ->
        conn
        |> put_flash(:alert, "You need a missionary profile to create prayer requests.")
        |> redirect(to: ~p"/dashboard")

      profile ->
        case Prayers.create_prayer_request(profile, params) do
          {:ok, prayer_request} ->
            conn
            |> put_flash(:notice, "Prayer request was successfully created.")
            |> redirect(to: ~p"/prayer-requests/#{prayer_request}")

          {:error, changeset} ->
            conn
            |> put_status(422)
            |> render(:new,
              page_title: "New Prayer Request",
              prayer_request: %PrayerRequest{},
              changeset: changeset,
              old: params
            )
        end
    end
  end

  def edit(conn, %{"id" => id}) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    with %PrayerRequest{} <- prayer_request,
         true <- can_manage?(prayer_request, user) do
      render(conn, :edit,
        page_title: "Edit Prayer Request",
        prayer_request: prayer_request,
        changeset: Prayers.change_prayer_request(prayer_request),
        old: %{}
      )
    else
      nil -> not_found(conn)
      false -> forbidden(conn)
    end
  end

  def update(conn, %{"id" => id} = params) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    with %PrayerRequest{} <- prayer_request,
         true <- can_manage?(prayer_request, user) do
      case Prayers.update_prayer_request(prayer_request, params) do
        {:ok, prayer_request} ->
          conn
          |> put_flash(:notice, "Prayer request was successfully updated.")
          |> redirect(to: ~p"/prayer-requests/#{prayer_request}")

        {:error, changeset} ->
          conn
          |> put_status(422)
          |> render(:edit,
            page_title: "Edit Prayer Request",
            prayer_request: prayer_request,
            changeset: changeset,
            old: params
          )
      end
    else
      nil -> not_found(conn)
      false -> forbidden(conn)
    end
  end

  def delete(conn, %{"id" => id}) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    with %PrayerRequest{} <- prayer_request,
         true <- can_manage?(prayer_request, user) do
      {:ok, _} = Prayers.delete_prayer_request(prayer_request)

      conn
      |> put_flash(:notice, "Prayer request was successfully deleted.")
      |> redirect(to: ~p"/prayer-requests")
    else
      nil -> not_found(conn)
      false -> forbidden(conn)
    end
  end

  def pray(conn, %{"id" => id}) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    cond do
      prayer_request == nil ->
        not_found(conn)

      not PrayerRequest.visible_to?(prayer_request, user) ->
        conn
        |> put_flash(:error, "You cannot access this prayer request.")
        |> redirect(to: ~p"/prayer-requests")

      prayer_request.missionary_profile.user_id == user.id ->
        conn
        |> put_flash(:error, "You cannot pray for your own requests.")
        |> redirect_back(prayer_request)

      Prayers.prayed?(user, prayer_request) ->
        conn
        |> put_flash(:info, "You have already prayed for this request.")
        |> redirect_back(prayer_request)

      not PrayerRequest.open?(prayer_request) ->
        conn
        |> put_flash(:info, "This prayer request is no longer accepting prayers.")
        |> redirect_back(prayer_request)

      true ->
        case Prayers.add_prayer(user, prayer_request) do
          {:ok, _} ->
            conn
            |> put_flash(:success, "Thank you for praying! Your prayer has been recorded.")
            |> redirect_back(prayer_request)

          {:error, _} ->
            conn
            |> put_flash(:info, "You have already prayed for this request.")
            |> redirect_back(prayer_request)
        end
    end
  end

  def unpray(conn, %{"id" => id}) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    case prayer_request && Prayers.remove_prayer(user, prayer_request) do
      :ok ->
        conn
        |> put_flash(:success, "Your prayer has been removed.")
        |> redirect_back(prayer_request)

      :not_prayed ->
        conn
        |> put_flash(:info, "You have not prayed for this request.")
        |> redirect_back(prayer_request)

      nil ->
        not_found(conn)
    end
  end

  def mark_answered(conn, %{"id" => id}) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    with %PrayerRequest{} <- prayer_request,
         true <- can_manage?(prayer_request, user) do
      case Prayers.mark_answered(prayer_request) do
        {:ok, prayer_request} ->
          conn
          |> put_flash(:success, "Prayer request has been marked as answered. Praise God!")
          |> redirect(to: ~p"/prayer-requests/#{prayer_request}")

        {:error, _} ->
          conn
          |> put_flash(:error, "Unable to update prayer request.")
          |> redirect_back(prayer_request)
      end
    else
      nil -> not_found(conn)
      false -> forbidden(conn)
    end
  end

  def reopen(conn, %{"id" => id}) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    with %PrayerRequest{} <- prayer_request,
         true <- can_manage?(prayer_request, user) do
      case Prayers.reopen(prayer_request) do
        {:ok, prayer_request} ->
          conn
          |> put_flash(:success, "Prayer request has been reopened.")
          |> redirect(to: ~p"/prayer-requests/#{prayer_request}")

        {:error, :already_open} ->
          conn
          |> put_flash(:info, "This prayer request is already open.")
          |> redirect_back(prayer_request)

        {:error, _} ->
          conn
          |> put_flash(:error, "Unable to reopen prayer request.")
          |> redirect_back(prayer_request)
      end
    else
      nil -> not_found(conn)
      false -> forbidden(conn)
    end
  end

  def prayer_warriors(conn, %{"id" => id} = params) do
    user = current_user(conn)
    prayer_request = Prayers.get_prayer_request(id)

    cond do
      prayer_request == nil ->
        not_found(conn)

      not PrayerRequest.visible_to?(prayer_request, user) ->
        conn
        |> put_flash(:error, "You cannot access this prayer request.")
        |> redirect(to: ~p"/prayer-requests")

      true ->
        prayer_actions = Prayers.list_prayer_warriors(prayer_request, params["page"] || 1)

        render(conn, :prayer_warriors,
          page_title: "Prayer Warriors",
          prayer_request: prayer_request,
          prayer_actions: prayer_actions,
          params: params
        )
    end
  end

  defp can_manage?(prayer_request, user) do
    user != nil and
      (User.admin?(user) or prayer_request.missionary_profile.user_id == user.id)
  end

  defp redirect_back(conn, prayer_request) do
    referer =
      conn
      |> get_req_header("referer")
      |> List.first()

    to =
      case referer do
        nil -> ~p"/prayer-requests/#{prayer_request}"
        url -> URI.parse(url).path || ~p"/prayer-requests/#{prayer_request}"
      end

    redirect(conn, to: to)
  end

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> put_view(html: SendfireWeb.ErrorHTML)
    |> render(:"404")
    |> halt()
  end

  defp forbidden(conn) do
    conn
    |> put_status(:forbidden)
    |> put_view(html: SendfireWeb.ErrorHTML)
    |> render(:"403")
    |> halt()
  end

  defp current_user(conn) do
    conn.assigns.current_scope && conn.assigns.current_scope.user
  end
end
