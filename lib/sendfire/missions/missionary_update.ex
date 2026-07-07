defmodule Sendfire.Missions.MissionaryUpdate do
  use Ecto.Schema
  import Ecto.Changeset

  # Status: 0=draft, 1=published, 2=archived
  @status_draft 0
  @status_published 1
  @status_archived 2

  # Visibility: 0=public, 1=followers, 2=private
  @visibility_public 0
  @visibility_followers 1
  @visibility_private 2

  schema "missionary_updates" do
    field(:title, :string)
    field(:update_type, :integer, default: 0)
    field(:status, :integer, default: 0)
    field(:is_urgent, :boolean, default: false)
    field(:tags, :string)
    field(:published_at, :utc_datetime)
    field(:visibility, :integer, default: 0)
    field(:content, :string)

    belongs_to(:user, Sendfire.Accounts.User)

    timestamps(type: :utc_datetime)
  end

  def status_draft, do: @status_draft
  def status_published, do: @status_published
  def status_archived, do: @status_archived

  def visibility_public, do: @visibility_public
  def visibility_followers, do: @visibility_followers
  def visibility_private, do: @visibility_private

  def changeset(update, attrs) do
    update
    |> cast(attrs, [
      :title,
      :update_type,
      :status,
      :is_urgent,
      :tags,
      :published_at,
      :visibility,
      :content,
      :user_id
    ])
    |> validate_required([:title])
    |> validate_length(:title, max: 255)
    |> validate_inclusion(:status, [@status_draft, @status_published, @status_archived])
    |> validate_inclusion(:visibility, [
      @visibility_public,
      @visibility_followers,
      @visibility_private
    ])
  end

  def draft?(%__MODULE__{status: @status_draft}), do: true
  def draft?(_), do: false

  def published?(%__MODULE__{status: @status_published}), do: true
  def published?(_), do: false

  def archived?(%__MODULE__{status: @status_archived}), do: true
  def archived?(_), do: false

  def public?(%__MODULE__{} = update) do
    update.status == @status_published and update.visibility == @visibility_public
  end

  def status_label(%__MODULE__{status: status}) do
    case status do
      @status_draft -> "Draft"
      @status_published -> "Published"
      @status_archived -> "Archived"
      _ -> "Unknown"
    end
  end

  def visibility_label(%__MODULE__{visibility: visibility}) do
    case visibility do
      @visibility_public -> "Public"
      @visibility_followers -> "Followers Only"
      @visibility_private -> "Private"
      _ -> "Unknown"
    end
  end

  def excerpt(update, length \\ 150)

  def excerpt(%__MODULE__{content: nil}, _length), do: ""

  def excerpt(%__MODULE__{content: content}, length) do
    text = content |> String.replace(~r/<[^>]*>/, "") |> String.trim()

    if String.length(text) <= length do
      text
    else
      String.slice(text, 0, length - 3) <> "..."
    end
  end
end
