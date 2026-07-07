defmodule Sendfire.Messaging.Conversation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "conversations" do
    field(:is_blocked, :boolean, default: false)
    field(:blocked_at, :utc_datetime)

    belongs_to(:sender, Sendfire.Accounts.User)
    belongs_to(:recipient, Sendfire.Accounts.User)
    has_many(:messages, Sendfire.Messaging.Message)

    timestamps(type: :utc_datetime)
  end

  def changeset(conversation, attrs) do
    conversation
    |> cast(attrs, [:sender_id, :recipient_id, :is_blocked, :blocked_at])
    |> validate_required([:sender_id, :recipient_id])
    |> unique_constraint([:sender_id, :recipient_id])
  end
end
