defmodule SendfireWeb.MissionaryProfileSettingsController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Accounts.User
  alias Sendfire.Missions
  alias Sendfire.Notifications
  alias Sendfire.Prayers

  plug(:require_missionary)

  def edit(conn, _params) do
    user = conn.assigns.current_scope.user

    if user.confirmed_at == nil do
      redirect(conn, to: ~p"/verify-email")
    else
      profile = ensure_profile(user)
      {organizations, pending_organization} = organization_options(profile)

      render(conn, :edit,
        page_title: "Profile Settings",
        profile: profile,
        organizations: organizations,
        pending_organization: pending_organization,
        errors: %{}
      )
    end
  end

  def update(conn, params) do
    user = conn.assigns.current_scope.user

    if user.confirmed_at == nil do
      redirect(conn, to: ~p"/verify-email")
    else
      profile = ensure_profile(user)

      requesting_new_org? = params["new_organization_name"] not in [nil, ""]
      has_existing_org? = params["organization_id"] not in [nil, ""]

      cond do
        requesting_new_org? and has_existing_org? ->
          render_edit_with_error(conn, profile, %{
            "organization_id" => [
              "Select an existing organization or request a new one, not both."
            ]
          })

        true ->
          {next_org_id, new_organization} =
            resolve_next_organization(profile, user, params, requesting_new_org?)

          organization_changed = (profile.organization_id || 0) != (next_org_id || 0)

          sensitive_flag = params["sensitive_flag"] in ["1", "true", "on"]

          safety_options =
            (params["safety_options"] || %{})
            |> Enum.filter(fn {_k, v} -> v in ["1", "true", "on", true] end)
            |> Map.new(fn {k, _} -> {k, true} end)

          update_attrs =
            %{
              "safety_mode" => params["safety_mode"],
              "accepting_messages" => params["accepting_messages"] in ["1", "true", "on"],
              "sensitive_flag" => sensitive_flag,
              "safety_options" => safety_options,
              "pseudonym" => if(sensitive_flag, do: params["pseudonym"], else: nil),
              "public_region" => if(sensitive_flag, do: params["public_region"], else: nil)
            }
            |> maybe_put_organization(organization_changed, next_org_id)

          case Missions.update_profile(profile, update_attrs) do
            {:ok, _profile} ->
              if (user.organization_id || 0) != (next_org_id || 0) do
                {:ok, _} = Accounts.assign_user_organization(user, next_org_id)
              end

              conn =
                put_flash(
                  conn,
                  :success,
                  "Profile settings updated successfully. Your safety and visibility preferences have been saved."
                )

              conn =
                cond do
                  new_organization != nil ->
                    put_flash(
                      conn,
                      :info,
                      "Your new organization request has been submitted to the administrator for review."
                    )

                  organization_changed and next_org_id != nil ->
                    put_flash(
                      conn,
                      :info,
                      "Your organization selection is pending verification by an organization manager."
                    )

                  true ->
                    conn
                end

              redirect(conn, to: ~p"/missionary-profile/settings")

            {:error, changeset} ->
              errors =
                changeset
                |> Ecto.Changeset.traverse_errors(fn {msg, opts} ->
                  Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
                    opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
                  end)
                end)
                |> Map.new(fn {k, v} -> {to_string(k), v} end)

              render_edit_with_error(conn, profile, errors)
          end
      end
    end
  end

  def preview(conn, params) do
    user = conn.assigns.current_scope.user
    profile = ensure_profile(user)

    safety_mode = parse_int(params["safety_mode"]) || profile.safety_mode

    sensitive_flag =
      case params["sensitive_flag"] do
        nil -> profile.sensitive_flag
        v -> v in ["1", "true", "on"]
      end

    preview_profile = %{
      profile
      | safety_mode: safety_mode,
        sensitive_flag: sensitive_flag,
        pseudonym: params["pseudonym"] || profile.pseudonym,
        public_region: params["public_region"] || profile.public_region
    }

    prayer_requests =
      Prayers.list_profile_prayer_requests(profile) |> Enum.take(5)

    render(conn, :preview,
      page_title: "Profile Preview",
      profile: profile,
      preview_profile: preview_profile,
      prayer_requests: prayer_requests,
      safety_mode: safety_mode,
      sensitive_flag: sensitive_flag
    )
  end

  defp maybe_put_organization(attrs, false, _next_org_id), do: attrs

  defp maybe_put_organization(attrs, true, next_org_id) do
    attrs
    |> Map.put("organization_id", next_org_id)
    |> Map.put(
      "organization_verification_status",
      if(next_org_id == nil, do: "none", else: "pending")
    )
  end

  defp resolve_next_organization(_profile, user, params, true) do
    {:ok, organization} =
      Accounts.request_organization(%{
        "name" => params["new_organization_name"],
        "description" => presence(params["new_organization_description"]),
        "contact_email" => presence(params["new_organization_contact_email"]),
        "requested_by_user_id" => user.id,
        "preferred_manager_user_id" =>
          if(params["new_organization_manager_self"] in ["1", "true", "on"],
            do: user.id,
            else: nil
          )
      })

    notify_admins_of_new_organization(organization, user)

    {organization.id, organization}
  end

  defp resolve_next_organization(profile, _user, params, false) do
    if Map.has_key?(params, "organization_id") do
      {parse_int(params["organization_id"]), nil}
    else
      {profile.organization_id, nil}
    end
  end

  defp notify_admins_of_new_organization(organization, requesting_user) do
    admins = Sendfire.Repo.all(admins_query())

    Enum.each(admins, fn admin ->
      Notifications.create_notification(admin, "new_organization_requested", %{
        "organization_id" => organization.id,
        "organization_name" => organization.name,
        "requested_by" => requesting_user.name
      })
    end)
  end

  defp admins_query do
    import Ecto.Query
    admin = User.role_value(:admin)
    from(u in User, where: u.role == ^admin)
  end

  defp render_edit_with_error(conn, profile, errors) do
    {organizations, pending_organization} = organization_options(profile)

    conn
    |> put_status(422)
    |> render(:edit,
      page_title: "Profile Settings",
      profile: profile,
      organizations: organizations,
      pending_organization: pending_organization,
      errors: errors
    )
  end

  defp organization_options(profile) do
    organizations = Accounts.list_approved_organizations()
    current = profile.organization

    if current && current.status == "pending" &&
         not Enum.any?(organizations, &(&1.id == current.id)) do
      {Enum.sort_by([current | organizations], &String.downcase(&1.name)), current}
    else
      {organizations, nil}
    end
  end

  defp ensure_profile(user) do
    org_id = user.organization_id

    user
    |> Missions.ensure_profile_for(org_id)
    |> Sendfire.Repo.preload([:user, :organization], force: true)
  end

  defp require_missionary(conn, _opts) do
    user = conn.assigns.current_scope.user

    if User.missionary?(user) do
      conn
    else
      conn
      |> put_status(:forbidden)
      |> put_view(html: SendfireWeb.ErrorHTML)
      |> render(:"403")
      |> halt()
    end
  end

  defp presence(nil), do: nil
  defp presence(""), do: nil
  defp presence(v), do: v

  defp parse_int(nil), do: nil
  defp parse_int(""), do: nil

  defp parse_int(v) when is_binary(v) do
    case Integer.parse(v) do
      {n, _} -> n
      _ -> nil
    end
  end

  defp parse_int(v) when is_integer(v), do: v
end
