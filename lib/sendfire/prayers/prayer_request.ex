defmodule Sendfire.Prayers.PrayerRequest do
  use Ecto.Schema
  import Ecto.Changeset

  alias Sendfire.Accounts.User
  alias Sendfire.Missions.MissionaryProfile

  # Status: 0=open, 1=answered, 2=closed
  @status_open 0
  @status_answered 1
  @status_closed 2

  # Urgency: 0=low, 1=medium, 2=high
  @urgency_low 0
  @urgency_medium 1
  @urgency_high 2

  schema "prayer_requests" do
    field(:title, :string)
    field(:body, :string)
    field(:tags, {:array, :string})
    field(:status, :integer, default: 0)
    field(:urgency, :integer, default: 0)
    field(:published_at, :utc_datetime)
    field(:visibility, :string, default: "public")
    field(:answered, :boolean, default: false)
    field(:answered_at, :utc_datetime)

    belongs_to(:missionary_profile, MissionaryProfile)
    has_many(:prayer_actions, Sendfire.Prayers.PrayerAction)

    timestamps(type: :utc_datetime)
  end

  def status_open, do: @status_open
  def status_answered, do: @status_answered
  def status_closed, do: @status_closed

  def urgency_low, do: @urgency_low
  def urgency_medium, do: @urgency_medium
  def urgency_high, do: @urgency_high

  def changeset(prayer_request, attrs) do
    prayer_request
    |> cast(attrs, [
      :title,
      :body,
      :tags,
      :status,
      :urgency,
      :published_at,
      :visibility,
      :answered,
      :answered_at,
      :missionary_profile_id
    ])
    |> validate_required([:title])
    |> validate_length(:title, max: 255)
    |> validate_length(:body, max: 10000)
    |> validate_inclusion(:status, [@status_open, @status_answered, @status_closed])
    |> validate_inclusion(:urgency, [@urgency_low, @urgency_medium, @urgency_high])
    |> validate_inclusion(:visibility, ["public", "followers", "private"])
  end

  def open?(%__MODULE__{status: @status_open}), do: true
  def open?(_), do: false

  def answered?(%__MODULE__{status: @status_answered}), do: true
  def answered?(_), do: false

  def closed?(%__MODULE__{status: @status_closed}), do: true
  def closed?(_), do: false

  def urgent?(%__MODULE__{urgency: @urgency_high}), do: true
  def urgent?(_), do: false

  def urgency_color(%__MODULE__{urgency: urgency}) do
    case urgency do
      @urgency_low -> "green"
      @urgency_medium -> "yellow"
      @urgency_high -> "orange"
      _ -> "gray"
    end
  end

  def urgency_key(%__MODULE__{urgency: urgency}) do
    case urgency do
      @urgency_low -> "low"
      @urgency_medium -> "medium"
      @urgency_high -> "high"
      _ -> "low"
    end
  end

  def status_key(%__MODULE__{status: status}) do
    case status do
      @status_open -> "open"
      @status_answered -> "answered"
      @status_closed -> "closed"
      _ -> "open"
    end
  end

  def tag_list(%__MODULE__{tags: tags}) when is_list(tags), do: Enum.join(tags, ", ")
  def tag_list(_), do: ""

  def parse_tag_list(value) when is_binary(value) do
    value
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  def parse_tag_list(_), do: []

  @doc "Whether this request is visible to the given user (nil for guests)."
  def visible_to?(%__MODULE__{} = pr, user) do
    profile = pr.missionary_profile

    approved? =
      match?(%MissionaryProfile{user: %User{}}, profile) and User.approved?(profile.user)

    cond do
      not approved? ->
        false

      user != nil and User.admin?(user) ->
        true

      user != nil and profile.user_id == user.id ->
        true

      pr.visibility == "public" ->
        true

      pr.visibility == "followers" ->
        user != nil and Sendfire.Social.following?(user, profile)

      true ->
        false
    end
  end

  @doc "Whether the given user can pray for this request."
  def can_be_prayed_for_by?(%__MODULE__{} = pr, user, already_prayed?) do
    cond do
      user == nil -> false
      not open?(pr) -> false
      not visible_to?(pr, user) -> false
      pr.missionary_profile && pr.missionary_profile.user_id == user.id -> false
      already_prayed? -> false
      true -> true
    end
  end
end
