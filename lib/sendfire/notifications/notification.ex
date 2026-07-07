defmodule Sendfire.Notifications.Notification do
  use Ecto.Schema
  import Ecto.Changeset

  schema "notifications" do
    field(:notification_type, :string)
    field(:payload, :map, default: %{})
    field(:read_at, :utc_datetime)

    belongs_to(:user, Sendfire.Accounts.User)

    timestamps(type: :utc_datetime)
  end

  def changeset(notification, attrs) do
    notification
    |> cast(attrs, [:user_id, :notification_type, :payload, :read_at])
    |> validate_required([:user_id, :notification_type])
  end

  def read?(%__MODULE__{read_at: read_at}), do: read_at != nil
end
