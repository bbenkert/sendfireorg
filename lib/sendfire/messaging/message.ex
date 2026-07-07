defmodule Sendfire.Messaging.Message do
  use Ecto.Schema
  import Ecto.Changeset

  alias Sendfire.Accounts.User

  @types ~w(direct prayer_request update_comment encouragement partnership system)
  @statuses ~w(sent delivered read archived blocked)

  schema "messages" do
    field(:subject, :string)
    field(:content, :string)
    field(:type, :string, default: "direct")
    field(:status, :string, default: "sent")
    field(:is_read, :boolean, default: false)
    field(:is_starred, :boolean, default: false)
    field(:is_archived, :boolean, default: false)
    field(:read_at, :utc_datetime)
    field(:replied_at, :utc_datetime)
    field(:thread_id, :string)
    field(:metadata, :map)
    field(:deleted_at, :utc_datetime)

    belongs_to(:conversation, Sendfire.Messaging.Conversation)
    belongs_to(:sender, User)
    belongs_to(:recipient, User)
    belongs_to(:parent, __MODULE__)
    has_many(:replies, __MODULE__, foreign_key: :parent_id)

    timestamps(type: :utc_datetime)
  end

  def types, do: @types
  def statuses, do: @statuses

  def changeset(message, attrs) do
    message
    |> cast(attrs, [
      :subject,
      :content,
      :type,
      :status,
      :sender_id,
      :recipient_id,
      :parent_id,
      :thread_id,
      :metadata,
      :conversation_id
    ])
    |> validate_required([:subject, :content, :sender_id, :recipient_id])
    |> validate_length(:subject, max: 255)
    |> validate_length(:content, max: 10000)
    |> validate_inclusion(:type, @types)
    |> put_thread_id()
  end

  defp put_thread_id(changeset) do
    if get_field(changeset, :thread_id) do
      changeset
    else
      put_change(changeset, :thread_id, Ecto.UUID.generate())
    end
  end

  def sent_by?(%__MODULE__{sender_id: sender_id}, user_id), do: sender_id == user_id

  def read?(%__MODULE__{is_read: is_read}), do: is_read

  def preview(message, length \\ 100)

  def preview(%__MODULE__{content: nil}, _length), do: ""

  def preview(%__MODULE__{content: content}, length) do
    text = content |> String.replace(~r/<[^>]*>/, "")

    if String.length(text) <= length do
      text
    else
      String.slice(text, 0, length - 3) <> "..."
    end
  end

  def can_be_viewed_by?(%__MODULE__{} = message, %User{} = user) do
    message.sender_id == user.id or message.recipient_id == user.id or User.admin?(user)
  end

  def type_display_name(%__MODULE__{type: type}) do
    case type do
      "direct" -> "Direct Message"
      "prayer_request" -> "Prayer Request"
      "update_comment" -> "Update Comment"
      "encouragement" -> "Encouragement"
      "partnership" -> "Partnership Inquiry"
      "system" -> "System Message"
      _ -> "Message"
    end
  end
end
