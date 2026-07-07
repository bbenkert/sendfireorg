defmodule SendfireWeb.Admin.OrganizationController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.Organization
  alias Sendfire.Accounts.User
  alias Sendfire.Missions
  alias Sendfire.Repo

  def index(conn, _params) do
    organizations = Accounts.admin_list_organizations()

    counts =
      Map.new(organizations, fn org ->
        {org.id,
         %{
           missionary_profiles: Missions.count_profiles_for_organization(org.id),
           users: Accounts.organization_users_count(org.id)
         }}
      end)

    render(conn, :index,
      page_title: "Manage Organizations",
      organizations: organizations,
      counts: counts
    )
  end

  def new(conn, _params) do
    render(conn, :new,
      page_title: "New Organization",
      changeset: Accounts.change_organization(%Organization{}),
      old: %{}
    )
  end

  def create(conn, params) do
    user = conn.assigns.current_scope.user

    attrs = %{
      "name" => params["name"],
      "description" => presence(params["description"]),
      "contact_email" => presence(params["contact_email"]),
      "status" => "approved"
    }

    case Accounts.create_organization(attrs) do
      {:ok, organization} ->
        organization
        |> Ecto.Changeset.change(
          approved_by_user_id: user.id,
          approved_at: DateTime.utc_now(:second),
          manager_user_id: user.id,
          settings: settings_payload(params)
        )
        |> Repo.update!()

        conn
        |> put_flash(:success, "Organization created successfully.")
        |> redirect(to: ~p"/admin/organizations")

      {:error, changeset} ->
        conn
        |> put_status(422)
        |> render(:new, page_title: "New Organization", changeset: changeset, old: params)
    end
  end

  def show(conn, %{"id" => id}) do
    organization =
      Accounts.get_organization!(id)
      |> Repo.preload([:requested_by, :preferred_manager, :manager])

    recent_missionaries = Missions.recent_profiles_for_organization(organization.id, 5)
    recent_members = Accounts.recent_organization_users(organization.id, 5)

    manager_candidates =
      [
        conn.assigns.current_scope.user,
        organization.manager,
        organization.requested_by,
        organization.preferred_manager
      ]
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq_by(& &1.id)

    render(conn, :show,
      page_title: organization.name,
      organization: organization,
      recent_missionaries: recent_missionaries,
      recent_members: recent_members,
      manager_candidates: manager_candidates,
      missionary_profiles_count: Missions.count_profiles_for_organization(organization.id),
      users_count: Accounts.organization_users_count(organization.id)
    )
  end

  def edit(conn, %{"id" => id}) do
    organization = Accounts.get_organization!(id)

    render(conn, :edit,
      page_title: "Edit Organization",
      organization: organization,
      changeset: Accounts.change_organization(organization),
      old: %{}
    )
  end

  def update(conn, %{"id" => id} = params) do
    organization = Accounts.get_organization!(id)

    attrs = %{
      "name" => params["name"],
      "description" => presence(params["description"]),
      "contact_email" => presence(params["contact_email"])
    }

    case Accounts.update_organization(organization, attrs) do
      {:ok, organization} ->
        organization
        |> Ecto.Changeset.change(
          settings: Map.merge(organization.settings || %{}, settings_payload(params))
        )
        |> Repo.update!()

        conn
        |> put_flash(:success, "Organization updated successfully.")
        |> redirect(to: ~p"/admin/organizations")

      {:error, changeset} ->
        conn
        |> put_status(422)
        |> render(:edit,
          page_title: "Edit Organization",
          organization: organization,
          changeset: changeset,
          old: params
        )
    end
  end

  def delete(conn, %{"id" => id}) do
    organization = Accounts.get_organization!(id)
    {:ok, _} = Accounts.delete_organization(organization)

    conn
    |> put_flash(:success, "Organization deleted successfully.")
    |> redirect(to: ~p"/admin/organizations")
  end

  def approve(conn, %{"id" => id} = params) do
    user = conn.assigns.current_scope.user
    organization = Accounts.get_organization!(id)

    if organization.status != "pending" do
      conn
      |> put_flash(:success, "This organization has already been reviewed.")
      |> redirect(to: ~p"/admin/organizations/#{organization}")
    else
      case resolve_manager(params) do
        {:error, message} ->
          conn
          |> put_flash(:error, message)
          |> redirect(to: ~p"/admin/organizations/#{organization}")

        {:ok, manager} ->
          manager = manager || user

          organization
          |> Ecto.Changeset.change(
            status: "approved",
            manager_user_id: manager.id,
            approved_by_user_id: user.id,
            approved_at: DateTime.utc_now(:second),
            rejected_by_user_id: nil,
            rejected_at: nil,
            rejection_reason: nil
          )
          |> Repo.update!()

          if manager.id != user.id and manager.organization_id != organization.id do
            {:ok, _} = Accounts.assign_user_organization(manager, organization.id)
          end

          conn
          |> put_flash(:success, "Organization approved successfully.")
          |> redirect(to: ~p"/admin/organizations/#{organization}")
      end
    end
  end

  def reject(conn, %{"id" => id} = params) do
    user = conn.assigns.current_scope.user
    organization = Accounts.get_organization!(id) |> Repo.preload(:requested_by)

    if organization.status == "rejected" do
      conn
      |> put_flash(:success, "This organization has already been rejected.")
      |> redirect(to: ~p"/admin/organizations/#{organization}")
    else
      organization
      |> Ecto.Changeset.change(
        status: "rejected",
        manager_user_id: nil,
        approved_by_user_id: nil,
        approved_at: nil,
        rejected_by_user_id: user.id,
        rejected_at: DateTime.utc_now(:second),
        rejection_reason: presence(params["rejection_reason"])
      )
      |> Repo.update!()

      if organization.requested_by do
        detach_organization_from_user(organization.requested_by, organization)
      end

      conn
      |> put_flash(:success, "Organization request rejected.")
      |> redirect(to: ~p"/admin/organizations")
    end
  end

  def update_manager(conn, %{"id" => id} = params) do
    user = conn.assigns.current_scope.user
    organization = Accounts.get_organization!(id)

    case resolve_manager(params) do
      {:error, message} ->
        conn
        |> put_flash(:error, message)
        |> redirect(to: ~p"/admin/organizations/#{organization}")

      {:ok, manager} ->
        manager = manager || user

        organization
        |> Ecto.Changeset.change(manager_user_id: manager.id)
        |> Repo.update!()

        if manager.id != user.id and manager.organization_id != organization.id do
          {:ok, _} = Accounts.assign_user_organization(manager, organization.id)
        end

        conn
        |> put_flash(:success, "Organization manager updated successfully.")
        |> redirect(to: ~p"/admin/organizations/#{organization}")
    end
  end

  def verify_missionary(conn, %{"id" => id, "profile_id" => profile_id}) do
    user = conn.assigns.current_scope.user
    organization = Accounts.get_organization!(id)
    profile = Missions.get_profile!(profile_id)

    cond do
      profile.organization_id != organization.id ->
        conn
        |> put_flash(:error, "This missionary is not associated with this organization.")
        |> redirect(to: ~p"/admin/organizations/#{organization}")

      profile.organization_verification_status == "verified" ->
        conn
        |> put_flash(:success, "This missionary is already verified for the organization.")
        |> redirect(to: ~p"/admin/organizations/#{organization}")

      true ->
        {:ok, _} = Missions.verify_profile_for_organization(profile, user.id)

        conn
        |> put_flash(:success, "Missionary verified for this organization.")
        |> redirect(to: ~p"/admin/organizations/#{organization}")
    end
  end

  defp resolve_manager(params) do
    cond do
      params["manager_email"] not in [nil, ""] ->
        case Accounts.get_user_by_email(params["manager_email"]) do
          nil ->
            {:error, "No active user was found with that email address."}

          %User{is_active: false} ->
            {:error, "The selected user is not currently active."}

          user ->
            {:ok, user}
        end

      params["manager_user_id"] not in [nil, ""] ->
        case Integer.parse(to_string(params["manager_user_id"])) do
          {user_id, _} when user_id > 0 ->
            case Repo.get(User, user_id) do
              nil -> {:error, "The selected manager could not be found."}
              %User{is_active: false} -> {:error, "The selected manager is not currently active."}
              user -> {:ok, user}
            end

          _ ->
            {:ok, nil}
        end

      true ->
        {:ok, nil}
    end
  end

  defp detach_organization_from_user(user, organization) do
    if user.organization_id == organization.id do
      {:ok, user} = Accounts.assign_user_organization(user, nil)

      case Missions.get_profile_by_user(user) do
        nil ->
          :ok

        profile ->
          profile
          |> Ecto.Changeset.change(
            organization_id: nil,
            organization_verification_status: "none",
            organization_verified_at: nil,
            organization_verifier_id: nil
          )
          |> Repo.update!()
      end
    end
  end

  defp settings_payload(params) do
    %{
      "require_approval" => params["require_approval"] in ["1", "true", "on"],
      "public_directory" => params["public_directory"] in ["1", "true", "on"],
      "allow_direct_messages" => params["allow_direct_messages"] in ["1", "true", "on"]
    }
  end

  defp presence(nil), do: nil
  defp presence(""), do: nil
  defp presence(v), do: v
end
