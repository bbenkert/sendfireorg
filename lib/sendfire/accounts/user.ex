defmodule Sendfire.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  # Roles: 0=supporter, 1=missionary, 2=admin, 3=organization_admin
  @roles %{supporter: 0, missionary: 1, admin: 2, organization_admin: 3}
  # Statuses: 0=pending, 1=approved, 2=flagged, 3=suspended
  @statuses %{pending: 0, approved: 1, flagged: 2, suspended: 3}

  schema "users" do
    field(:name, :string)
    field(:email, :string)
    field(:password, :string, virtual: true, redact: true)
    field(:hashed_password, :string, redact: true)
    field(:confirmed_at, :utc_datetime)
    field(:authenticated_at, :utc_datetime, virtual: true)
    field(:role, :integer, default: 0)
    field(:status, :integer, default: 0)
    field(:is_active, :boolean, default: true)
    field(:current_sign_in_ip, :string)
    field(:current_sign_in_at, :utc_datetime)
    field(:sign_in_count, :integer, default: 0)

    belongs_to(:organization, Sendfire.Accounts.Organization)
    has_one(:missionary_profile, Sendfire.Missions.MissionaryProfile)
    has_many(:missionary_updates, Sendfire.Missions.MissionaryUpdate)
    has_many(:prayer_actions, Sendfire.Prayers.PrayerAction)
    has_many(:follows, Sendfire.Social.Follow)

    timestamps(type: :utc_datetime)
  end

  def roles, do: @roles
  def statuses, do: @statuses

  def role_value(key), do: Map.fetch!(@roles, key)
  def status_value(key), do: Map.fetch!(@statuses, key)

  def role_key(%__MODULE__{role: role}) do
    Enum.find_value(@roles, :supporter, fn {k, v} -> if v == role, do: k end)
  end

  def status_key(%__MODULE__{status: status}) do
    Enum.find_value(@statuses, :pending, fn {k, v} -> if v == status, do: k end)
  end

  def role_label(user) do
    case role_key(user) do
      :supporter -> "Supporter"
      :missionary -> "Missionary"
      :admin -> "Admin"
      :organization_admin -> "Organization Admin"
    end
  end

  def status_label(user) do
    case status_key(user) do
      :pending -> "Pending"
      :approved -> "Approved"
      :flagged -> "Flagged"
      :suspended -> "Suspended"
    end
  end

  def supporter?(user), do: role_key(user) == :supporter
  def missionary?(user), do: role_key(user) == :missionary
  def admin?(user), do: role_key(user) == :admin
  def organization_admin?(user), do: role_key(user) == :organization_admin

  def pending?(user), do: status_key(user) == :pending
  def approved?(user), do: status_key(user) == :approved
  def flagged?(user), do: status_key(user) == :flagged
  def suspended?(user), do: status_key(user) == :suspended

  @doc """
  A user changeset for registration, mirroring the Laravel register form:
  name, email, password (min 8, confirmed), role (supporter|missionary),
  optional organization.
  """
  def registration_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:name, :email, :password, :role, :organization_id])
    |> validate_required([:name])
    |> validate_length(:name, max: 255)
    |> validate_inclusion(:role, [@roles.supporter, @roles.missionary])
    |> validate_email(Keyword.put(opts, :require_email_change, false))
    |> validate_confirmation(:password, message: "does not match password")
    |> validate_password(opts)
  end

  @doc "A changeset for updating profile information (name and email)."
  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [:name, :email])
    |> validate_required([:name, :email])
    |> validate_length(:name, max: 255)
    |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
      message: "must have the @ sign and no spaces"
    )
    |> validate_length(:email, max: 160)
    |> unsafe_validate_unique(:email, Sendfire.Repo)
    |> unique_constraint(:email)
  end

  @doc "A changeset for admin edits of a user."
  def admin_changeset(user, attrs) do
    user
    |> cast(attrs, [:name, :email, :role, :status, :is_active, :organization_id])
    |> validate_required([:name, :email, :role, :status])
    |> validate_inclusion(:role, Map.values(@roles))
    |> validate_inclusion(:status, Map.values(@statuses))
    |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
      message: "must have the @ sign and no spaces"
    )
    |> unsafe_validate_unique(:email, Sendfire.Repo)
    |> unique_constraint(:email)
  end

  @doc "A changeset for tracking sign-in metadata."
  def sign_in_changeset(user, ip) do
    change(user,
      current_sign_in_ip: ip,
      current_sign_in_at: DateTime.utc_now(:second),
      sign_in_count: (user.sign_in_count || 0) + 1
    )
  end

  @doc "A changeset for changing the user's status."
  def status_changeset(user, status) when is_integer(status) do
    change(user, status: status)
  end

  @doc """
  A user changeset for registering or changing the email.

  It requires the email to change otherwise an error is added.

  ## Options

    * `:validate_unique` - Set to false if you don't want to validate the
      uniqueness of the email, useful when displaying live validations.
      Defaults to `true`.
  """
  def email_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:email])
    |> validate_email(opts)
  end

  defp validate_email(changeset, opts) do
    changeset =
      changeset
      |> validate_required([:email])
      |> validate_format(:email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
        message: "must have the @ sign and no spaces"
      )
      |> validate_length(:email, max: 160)

    if Keyword.get(opts, :validate_unique, true) do
      changeset =
        changeset
        |> unsafe_validate_unique(:email, Sendfire.Repo)
        |> unique_constraint(:email)

      if Keyword.get(opts, :require_email_change, true) do
        validate_email_changed(changeset)
      else
        changeset
      end
    else
      changeset
    end
  end

  defp validate_email_changed(changeset) do
    if get_field(changeset, :email) && get_change(changeset, :email) == nil do
      add_error(changeset, :email, "did not change")
    else
      changeset
    end
  end

  @doc """
  A user changeset for changing the password.

  It is important to validate the length of the password, as long passwords may
  be very expensive to hash for certain algorithms.

  ## Options

    * `:hash_password` - Hashes the password so it can be stored securely
      in the database and ensures the password field is cleared to prevent
      leaks in the logs. If password hashing is not needed and clearing the
      password field is not desired (like when using this changeset for
      validations on a LiveView form), this option can be set to `false`.
      Defaults to `true`.
  """
  def password_changeset(user, attrs, opts \\ []) do
    user
    |> cast(attrs, [:password])
    |> validate_confirmation(:password, message: "does not match password")
    |> validate_password(opts)
  end

  defp validate_password(changeset, opts) do
    changeset
    |> validate_required([:password])
    |> validate_length(:password, min: 8, max: 72)
    # Examples of additional password validation:
    # |> validate_format(:password, ~r/[a-z]/, message: "at least one lower case character")
    # |> validate_format(:password, ~r/[A-Z]/, message: "at least one upper case character")
    # |> validate_format(:password, ~r/[!?@#$%^&*_0-9]/, message: "at least one digit or punctuation character")
    |> maybe_hash_password(opts)
  end

  defp maybe_hash_password(changeset, opts) do
    hash_password? = Keyword.get(opts, :hash_password, true)
    password = get_change(changeset, :password)

    if hash_password? && password && changeset.valid? do
      changeset
      # If using Bcrypt, then further validate it is at most 72 bytes long
      |> validate_length(:password, max: 72, count: :bytes)
      # Hashing could be done with `Ecto.Changeset.prepare_changes/2`, but that
      # would keep the database transaction open longer and hurt performance.
      |> put_change(:hashed_password, Bcrypt.hash_pwd_salt(password))
      |> delete_change(:password)
    else
      changeset
    end
  end

  @doc """
  Confirms the account by setting `confirmed_at`.
  """
  def confirm_changeset(user) do
    now = DateTime.utc_now(:second)
    change(user, confirmed_at: now)
  end

  @doc """
  Verifies the password.

  If there is no user or the user doesn't have a password, we call
  `Bcrypt.no_user_verify/0` to avoid timing attacks.
  """
  def valid_password?(%Sendfire.Accounts.User{hashed_password: hashed_password}, password)
      when is_binary(hashed_password) and byte_size(password) > 0 do
    Bcrypt.verify_pass(password, hashed_password)
  end

  def valid_password?(_, _) do
    Bcrypt.no_user_verify()
    false
  end
end
