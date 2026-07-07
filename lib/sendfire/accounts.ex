defmodule Sendfire.Accounts do
  @moduledoc """
  The Accounts context.
  """

  import Ecto.Query, warn: false
  alias Sendfire.Repo

  alias Sendfire.Accounts.{Organization, User, UserToken, UserNotifier}

  ## Database getters

  @doc """
  Gets a user by email.

  ## Examples

      iex> get_user_by_email("foo@example.com")
      %User{}

      iex> get_user_by_email("unknown@example.com")
      nil

  """
  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: email)
  end

  @doc """
  Gets a user by email and password.

  ## Examples

      iex> get_user_by_email_and_password("foo@example.com", "correct_password")
      %User{}

      iex> get_user_by_email_and_password("foo@example.com", "invalid_password")
      nil

  """
  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email)
    if User.valid_password?(user, password), do: user
  end

  @doc """
  Gets a single user.

  Raises `Ecto.NoResultsError` if the User does not exist.

  ## Examples

      iex> get_user!(123)
      %User{}

      iex> get_user!(456)
      ** (Ecto.NoResultsError)

  """
  def get_user!(id), do: Repo.get!(User, id)

  ## User registration

  @doc """
  Registers a user with the Laravel-style registration form:
  name, email, password (confirmed), role (supporter or missionary),
  optional organization. New users start with pending status.
  """
  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  @doc "Returns a changeset for the registration form."
  def change_user_registration(%User{} = user, attrs \\ %{}) do
    User.registration_changeset(user, attrs, hash_password: false, validate_unique: false)
  end

  ## Settings

  @doc """
  Checks whether the user is in sudo mode.

  The user is in sudo mode when the last authentication was done no further
  than 20 minutes ago. The limit can be given as second argument in minutes.
  """
  def sudo_mode?(user, minutes \\ -20)

  def sudo_mode?(%User{authenticated_at: ts}, minutes) when is_struct(ts, DateTime) do
    DateTime.after?(ts, DateTime.utc_now() |> DateTime.add(minutes, :minute))
  end

  def sudo_mode?(_user, _minutes), do: false

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user email.

  See `Sendfire.Accounts.User.email_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_email(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_email(user, attrs \\ %{}, opts \\ []) do
    User.email_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user email using the given token.

  If the token matches, the user email is updated and the token is deleted.
  """
  def update_user_email(user, token) do
    context = "change:#{user.email}"

    Repo.transact(fn ->
      with {:ok, query} <- UserToken.verify_change_email_token_query(token, context),
           %UserToken{sent_to: email} <- Repo.one(query),
           {:ok, user} <- Repo.update(User.email_changeset(user, %{email: email})),
           {_count, _result} <-
             Repo.delete_all(from(UserToken, where: [user_id: ^user.id, context: ^context])) do
        {:ok, user}
      else
        _ -> {:error, :transaction_aborted}
      end
    end)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user password.

  See `Sendfire.Accounts.User.password_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_password(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_password(user, attrs \\ %{}, opts \\ []) do
    User.password_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user password.

  Returns a tuple with the updated user, as well as a list of expired tokens.

  ## Examples

      iex> update_user_password(user, %{password: ...})
      {:ok, {%User{}, [...]}}

      iex> update_user_password(user, %{password: "too short"})
      {:error, %Ecto.Changeset{}}

  """
  def update_user_password(user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> update_user_and_delete_all_tokens()
  end

  ## Session

  @doc """
  Generates a session token.
  """
  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  @doc """
  Gets the user with the given signed token.

  If the token is valid `{user, token_inserted_at}` is returned, otherwise `nil` is returned.
  """
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  @doc """
  Gets the user with the given magic link token.
  """
  def get_user_by_magic_link_token(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {user, _token} <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Logs the user in by magic link.

  There are three cases to consider:

  1. The user has already confirmed their email. They are logged in
     and the magic link is expired.

  2. The user has not confirmed their email and no password is set.
     In this case, the user gets confirmed, logged in, and all tokens -
     including session ones - are expired. In theory, no other tokens
     exist but we delete all of them for best security practices.

  3. The user has not confirmed their email but a password is set.
     This cannot happen in the default implementation but may be the
     source of security pitfalls. See the "Mixing magic link and password registration" section of
     `mix help phx.gen.auth`.
  """
  def login_user_by_magic_link(token) do
    {:ok, query} = UserToken.verify_magic_link_token_query(token)

    case Repo.one(query) do
      # Prevent session fixation attacks by disallowing magic links for unconfirmed users with password
      {%User{confirmed_at: nil, hashed_password: hash}, _token} when not is_nil(hash) ->
        raise """
        magic link log in is not allowed for unconfirmed users with a password set!

        This cannot happen with the default implementation, which indicates that you
        might have adapted the code to a different use case. Please make sure to read the
        "Mixing magic link and password registration" section of `mix help phx.gen.auth`.
        """

      {%User{confirmed_at: nil} = user, _token} ->
        user
        |> User.confirm_changeset()
        |> update_user_and_delete_all_tokens()

      {user, token} ->
        Repo.delete!(token)
        {:ok, {user, []}}

      nil ->
        {:error, :not_found}
    end
  end

  @doc ~S"""
  Delivers the update email instructions to the given user.

  ## Examples

      iex> deliver_user_update_email_instructions(user, current_email, &url(~p"/users/settings/confirm-email/#{&1}"))
      {:ok, %{to: ..., body: ...}}

  """
  def deliver_user_update_email_instructions(%User{} = user, current_email, update_email_url_fun)
      when is_function(update_email_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "change:#{current_email}")

    Repo.insert!(user_token)
    UserNotifier.deliver_update_email_instructions(user, update_email_url_fun.(encoded_token))
  end

  @doc """
  Delivers the magic link login instructions to the given user.
  """
  def deliver_login_instructions(%User{} = user, magic_link_url_fun)
      when is_function(magic_link_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "login")
    Repo.insert!(user_token)
    UserNotifier.deliver_login_instructions(user, magic_link_url_fun.(encoded_token))
  end

  @doc """
  Deletes the signed token with the given context.
  """
  def delete_user_session_token(token) do
    Repo.delete_all(from(UserToken, where: [token: ^token, context: "session"]))
    :ok
  end

  ## Token helper

  defp update_user_and_delete_all_tokens(changeset) do
    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset) do
        tokens_to_expire = Repo.all_by(UserToken, user_id: user.id)

        Repo.delete_all(from(t in UserToken, where: t.id in ^Enum.map(tokens_to_expire, & &1.id)))

        {:ok, {user, tokens_to_expire}}
      end
    end)
  end

  ## Email confirmation (Laravel-style "verify email")

  @doc "Delivers email verification instructions to the user."
  def deliver_user_confirmation_instructions(%User{} = user, confirmation_url_fun)
      when is_function(confirmation_url_fun, 1) do
    if user.confirmed_at do
      {:error, :already_confirmed}
    else
      {encoded_token, user_token} = UserToken.build_email_token(user, "confirm")
      Repo.insert!(user_token)
      UserNotifier.deliver_confirmation_instructions(user, confirmation_url_fun.(encoded_token))
    end
  end

  @doc """
  Confirms a user by the given token. Mirrors the Laravel behavior of
  auto-approving supporters once their email is verified.
  """
  def confirm_user(token) do
    with {:ok, query} <- UserToken.verify_email_token_query(token, "confirm"),
         %User{} = user <- Repo.one(query) do
      confirm_user!(user)
    else
      _ -> :error
    end
  end

  @doc "Confirms the given user directly (also used after token lookup)."
  def confirm_user!(%User{} = user) do
    changeset = User.confirm_changeset(user)

    changeset =
      if User.supporter?(user) and User.pending?(user) do
        Ecto.Changeset.change(changeset, status: User.status_value(:approved))
      else
        changeset
      end

    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset),
           {_, _} <-
             Repo.delete_all(UserToken.by_user_and_contexts_query(user, ["confirm"])) do
        {:ok, user}
      end
    end)
  end

  ## Password reset

  @doc "Delivers reset password instructions to the given user."
  def deliver_user_reset_password_instructions(%User{} = user, reset_password_url_fun)
      when is_function(reset_password_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "reset_password")
    Repo.insert!(user_token)
    UserNotifier.deliver_reset_password_instructions(user, reset_password_url_fun.(encoded_token))
  end

  @doc "Gets the user by reset password token."
  def get_user_by_reset_password_token(token) do
    with {:ok, query} <- UserToken.verify_email_token_query(token, "reset_password"),
         %User{} = user <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  @doc "Resets the user password and deletes all tokens."
  def reset_user_password(user, attrs) do
    Repo.transact(fn ->
      with {:ok, user} <-
             user
             |> User.password_changeset(attrs)
             |> Repo.update(),
           {_, _} <- Repo.delete_all(UserToken.by_user_and_contexts_query(user, :all)) do
        {:ok, user}
      end
    end)
    |> case do
      {:ok, user} -> {:ok, user}
      {:error, %Ecto.Changeset{} = changeset} -> {:error, changeset}
      {:error, _} -> {:error, User.password_changeset(user, attrs)}
    end
  end

  ## Profile / sign-in tracking

  @doc "Returns a changeset for the profile edit form (name + email)."
  def change_user_profile(%User{} = user, attrs \\ %{}) do
    User.profile_changeset(user, attrs)
  end

  @doc """
  Updates name/email. Like Laravel's ProfileController, changing the email
  resets email verification.
  """
  def update_user_profile(%User{} = user, attrs) do
    changeset = User.profile_changeset(user, attrs)

    changeset =
      if Ecto.Changeset.get_change(changeset, :email) do
        Ecto.Changeset.put_change(changeset, :confirmed_at, nil)
      else
        changeset
      end

    Repo.update(changeset)
  end

  @doc "Records sign-in metadata (ip, timestamp, count)."
  def track_sign_in(%User{} = user, ip) do
    user
    |> User.sign_in_changeset(ip)
    |> Repo.update()
  end

  @doc "Deletes the user account (Laravel profile destroy)."
  def delete_user(%User{} = user), do: Repo.delete(user)

  ## Organizations

  def list_approved_organizations do
    Repo.all(from(o in Organization, where: o.status == "approved", order_by: o.name))
  end

  def list_organizations(opts \\ %{}) do
    query = from(o in Organization, order_by: [desc: o.inserted_at])

    query =
      case opts["status"] do
        nil -> query
        "" -> query
        status -> from(o in query, where: o.status == ^status)
      end

    query =
      case opts["search"] do
        nil ->
          query

        "" ->
          query

        search ->
          term = "%#{search}%"
          from(o in query, where: like(o.name, ^term) or like(o.contact_email, ^term))
      end

    Repo.all(query)
  end

  def get_organization!(id), do: Repo.get!(Organization, id)

  def get_organization(id), do: Repo.get(Organization, id)

  def change_organization(%Organization{} = organization, attrs \\ %{}) do
    Organization.changeset(organization, attrs)
  end

  def create_organization(attrs) do
    %Organization{}
    |> Organization.changeset(attrs)
    |> Repo.insert()
  end

  @doc "Create a pending organization requested during missionary registration."
  def request_organization(attrs) do
    %Organization{}
    |> Organization.request_changeset(attrs)
    |> Repo.insert()
  end

  def update_organization(%Organization{} = organization, attrs) do
    organization
    |> Organization.changeset(attrs)
    |> Repo.update()
  end

  def delete_organization(%Organization{} = organization), do: Repo.delete(organization)

  def approve_organization(%Organization{} = organization, %User{} = admin) do
    organization
    |> Ecto.Changeset.change(
      status: "approved",
      approved_by_user_id: admin.id,
      approved_at: DateTime.utc_now(:second),
      rejected_by_user_id: nil,
      rejected_at: nil,
      rejection_reason: nil,
      manager_user_id: organization.manager_user_id || organization.preferred_manager_user_id
    )
    |> Repo.update()
  end

  def reject_organization(%Organization{} = organization, %User{} = admin, reason \\ nil) do
    organization
    |> Ecto.Changeset.change(
      status: "rejected",
      rejected_by_user_id: admin.id,
      rejected_at: DateTime.utc_now(:second),
      rejection_reason: reason
    )
    |> Repo.update()
  end

  ## Admin: users

  @doc """
  Admin user listing with optional filters: "search", "role", "status", "page".
  """
  def list_users(opts \\ %{}) do
    page = to_int(opts["page"] || 1)
    per_page = 20

    query =
      from(u in User,
        order_by: [desc: u.inserted_at],
        preload: [:organization]
      )

    query =
      case opts["search"] do
        nil ->
          query

        "" ->
          query

        search ->
          term = "%#{search}%"
          from(u in query, where: like(u.name, ^term) or like(u.email, ^term))
      end

    query =
      case parse_int(opts["role"]) do
        nil -> query
        role -> from(u in query, where: u.role == ^role)
      end

    query =
      case parse_int(opts["status"]) do
        nil -> query
        status -> from(u in query, where: u.status == ^status)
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

  def get_user_with_associations!(id) do
    Repo.get!(User, id)
    |> Repo.preload([:organization, missionary_profile: [:organization]])
  end

  def change_user_admin(%User{} = user, attrs \\ %{}) do
    User.admin_changeset(user, attrs)
  end

  def admin_update_user(%User{} = user, attrs) do
    user
    |> User.admin_changeset(attrs)
    |> Repo.update()
  end

  def update_user_status(%User{} = user, status) when is_integer(status) do
    user
    |> User.status_changeset(status)
    |> Repo.update()
  end

  def count_users, do: Repo.aggregate(User, :count)

  def count_users_by_role(role_key) do
    role = User.role_value(role_key)
    Repo.aggregate(from(u in User, where: u.role == ^role), :count)
  end

  def count_users_by_status(status_key) do
    status = User.status_value(status_key)
    Repo.aggregate(from(u in User, where: u.status == ^status), :count)
  end

  def count_missionaries_by_status(status_key) do
    status = User.status_value(status_key)
    role = User.role_value(:missionary)
    Repo.aggregate(from(u in User, where: u.role == ^role and u.status == ^status), :count)
  end

  def recent_users(limit \\ 5) do
    Repo.all(from(u in User, order_by: [desc: u.inserted_at], limit: ^limit))
  end

  def count_users_since(%DateTime{} = since) do
    Repo.aggregate(from(u in User, where: u.inserted_at >= ^since), :count)
  end

  def count_missionaries_since(%DateTime{} = since) do
    role = User.role_value(:missionary)

    Repo.aggregate(
      from(u in User, where: u.role == ^role and u.inserted_at >= ^since),
      :count
    )
  end

  def count_organizations, do: Repo.aggregate(Organization, :count)

  def recent_organizations(limit \\ 5) do
    Repo.all(from(o in Organization, order_by: [desc: o.inserted_at], limit: ^limit))
  end

  @doc "Organizations with at least one approved missionary profile."
  def count_active_organizations do
    approved = User.status_value(:approved)

    Repo.one(
      from(o in Organization,
        join: p in Sendfire.Missions.MissionaryProfile,
        on: p.organization_id == o.id,
        join: u in User,
        on: u.id == p.user_id,
        where: u.status == ^approved,
        select: count(o.id, :distinct)
      )
    ) || 0
  end

  @doc "Admin organization listing: pending first, then approved, newest updated first."
  def admin_list_organizations do
    Repo.all(
      from(o in Organization,
        order_by: [
          asc:
            fragment(
              "CASE WHEN ? = 'pending' THEN 0 WHEN ? = 'approved' THEN 1 ELSE 2 END",
              o.status,
              o.status
            ),
          desc: o.updated_at
        ]
      )
    )
  end

  def organization_users_count(organization_id) do
    Repo.aggregate(from(u in User, where: u.organization_id == ^organization_id), :count)
  end

  def recent_organization_users(organization_id, limit \\ 5) do
    Repo.all(
      from(u in User,
        where: u.organization_id == ^organization_id,
        order_by: [desc: u.inserted_at],
        limit: ^limit
      )
    )
  end

  def assign_user_organization(%User{} = user, organization_id) do
    user
    |> Ecto.Changeset.change(organization_id: organization_id)
    |> Repo.update()
  end

  @doc "Pending missionaries for admin review."
  def pending_missionaries(limit \\ nil) do
    role = User.role_value(:missionary)
    pending = User.status_value(:pending)

    query =
      from(u in User,
        where: u.role == ^role and u.status == ^pending,
        order_by: [desc: u.inserted_at],
        preload: [missionary_profile: [:organization]]
      )

    query = if limit, do: limit(query, ^limit), else: query
    Repo.all(query)
  end

  def pending_organizations do
    Repo.all(
      from(o in Organization,
        where: o.status == "pending",
        order_by: [desc: o.inserted_at],
        preload: [:requested_by, :preferred_manager]
      )
    )
  end

  defp parse_int(nil), do: nil
  defp parse_int(""), do: nil
  defp parse_int(value) when is_integer(value), do: value

  defp parse_int(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} -> n
      _ -> nil
    end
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
