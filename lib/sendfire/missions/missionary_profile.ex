defmodule Sendfire.Missions.MissionaryProfile do
  use Ecto.Schema
  import Ecto.Changeset

  alias Sendfire.Accounts.User

  # Safety modes: 0=public, 1=limited, 2=private
  @safety_mode_public 0
  @safety_mode_limited 1
  @safety_mode_private 2

  schema "missionary_profiles" do
    field(:bio, :string)
    field(:ministry_focus, :string)
    field(:country, :string)
    field(:city, :string)
    field(:giving_links, :string)
    field(:website_url, :string)
    field(:social_media_links, :string)
    field(:started_ministry_at, :date)
    field(:ministry_description, :string)
    field(:accepting_messages, :boolean, default: true)
    field(:slug, :string)
    field(:sensitive_flag, :boolean, default: false)
    field(:public_profile_level, :integer, default: 0)
    field(:pseudonym, :string)
    field(:public_region, :string)
    field(:safety_options, :map, default: %{})
    field(:safety_mode, :integer, default: 0)
    field(:organization_verification_status, :string, default: "none")
    field(:organization_verified_at, :utc_datetime)

    belongs_to(:user, User)
    belongs_to(:organization, Sendfire.Accounts.Organization)
    belongs_to(:organization_verifier, User, foreign_key: :organization_verifier_id)
    has_many(:prayer_requests, Sendfire.Prayers.PrayerRequest)

    timestamps(type: :utc_datetime)
  end

  def safety_mode_public, do: @safety_mode_public
  def safety_mode_limited, do: @safety_mode_limited
  def safety_mode_private, do: @safety_mode_private

  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [
      :bio,
      :ministry_focus,
      :country,
      :city,
      :giving_links,
      :website_url,
      :social_media_links,
      :started_ministry_at,
      :ministry_description,
      :accepting_messages,
      :slug,
      :sensitive_flag,
      :public_profile_level,
      :pseudonym,
      :public_region,
      :safety_options,
      :safety_mode,
      :organization_id
    ])
    |> validate_length(:bio, max: 5000)
    |> validate_length(:ministry_description, max: 10000)
    |> validate_inclusion(:safety_mode, [0, 1, 2])
    |> unique_constraint(:slug)
    |> unique_constraint(:user_id)
  end

  def create_changeset(profile, attrs) do
    profile
    |> cast(attrs, [
      :user_id,
      :organization_id,
      :accepting_messages,
      :safety_mode,
      :safety_options,
      :organization_verification_status
    ])
    |> validate_required([:user_id])
    |> unique_constraint(:user_id)
  end

  def public_mode?(%__MODULE__{safety_mode: @safety_mode_public}), do: true
  def public_mode?(_), do: false

  def limited_mode?(%__MODULE__{safety_mode: @safety_mode_limited}), do: true
  def limited_mode?(_), do: false

  def private_mode?(%__MODULE__{safety_mode: @safety_mode_private}), do: true
  def private_mode?(_), do: false

  def organization_verified?(%__MODULE__{organization_verification_status: "verified"}), do: true
  def organization_verified?(_), do: false

  def organization_status_label(%__MODULE__{} = profile) do
    case profile.organization_verification_status do
      "verified" -> "Verified"
      "pending" -> "Pending Verification"
      "rejected" -> "Verification Denied"
      _ -> "No Organization Listed"
    end
  end

  @doc "Safe display name honoring the sensitive flag / pseudonym."
  def display_name(%__MODULE__{} = profile) do
    cond do
      profile.sensitive_flag && present?(profile.pseudonym) -> profile.pseudonym
      profile.sensitive_flag -> "Anonymous Missionary"
      match?(%User{}, profile.user) -> profile.user.name
      true -> "Anonymous"
    end
  end

  def location_display(%__MODULE__{} = profile) do
    [profile.city, profile.country]
    |> Enum.filter(&present?/1)
    |> Enum.join(", ")
  end

  @doc "Location string appropriate for the profile's safety mode."
  def location_display_for(%__MODULE__{} = profile, mode \\ nil) do
    mode = mode || profile.safety_mode

    cond do
      profile.sensitive_flag ->
        if present?(profile.public_region), do: profile.public_region, else: "Undisclosed Region"

      mode == @safety_mode_public ->
        location_display(profile)

      mode == @safety_mode_limited ->
        if present?(profile.country), do: profile.country, else: "Undisclosed"

      mode == @safety_mode_private ->
        "Private Location"

      true ->
        "Undisclosed"
    end
  end

  @doc "Whether this profile is visible to the given viewer (nil for guests)."
  def visible_to?(%__MODULE__{} = profile, viewer) do
    approved? = match?(%User{}, profile.user) and User.approved?(profile.user)

    cond do
      not approved? ->
        false

      profile.safety_mode == @safety_mode_public ->
        true

      profile.safety_mode == @safety_mode_limited ->
        viewer != nil and
          (User.supporter?(viewer) or User.admin?(viewer) or viewer.id == profile.user_id)

      profile.safety_mode == @safety_mode_private ->
        viewer != nil and (User.admin?(viewer) or viewer.id == profile.user_id)

      true ->
        false
    end
  end

  @doc "Whether the given user can send messages to this missionary."
  def can_receive_messages_from?(%__MODULE__{} = profile, viewer) do
    cond do
      viewer == nil -> false
      User.admin?(viewer) -> true
      not profile.accepting_messages -> false
      viewer.id == profile.user_id -> false
      not visible_to?(profile, viewer) -> false
      true -> User.supporter?(viewer)
    end
  end

  def safety_mode_display(%__MODULE__{safety_mode: mode}) do
    case mode do
      @safety_mode_public -> "Public Profile"
      @safety_mode_limited -> "Limited Visibility"
      @safety_mode_private -> "Private Profile"
      _ -> "Unknown"
    end
  end

  @doc "Parse giving links (JSON array or comma/newline separated) into a list."
  def giving_links_list(%__MODULE__{giving_links: nil}), do: []
  def giving_links_list(%__MODULE__{giving_links: ""}), do: []

  def giving_links_list(%__MODULE__{giving_links: links}) do
    if String.starts_with?(links, "[") do
      case Jason.decode(links) do
        {:ok, list} when is_list(list) -> list
        _ -> []
      end
    else
      links
      |> String.split(~r/[,\n\r]+/)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
    end
  end

  defp present?(nil), do: false
  defp present?(""), do: false
  defp present?(_), do: true
end
