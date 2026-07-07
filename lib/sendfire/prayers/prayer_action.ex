defmodule Sendfire.Prayers.PrayerAction do
  use Ecto.Schema
  import Ecto.Changeset

  schema "prayer_actions" do
    belongs_to(:prayer_request, Sendfire.Prayers.PrayerRequest)
    belongs_to(:user, Sendfire.Accounts.User)

    timestamps(type: :utc_datetime)
  end

  def changeset(prayer_action, attrs) do
    prayer_action
    |> cast(attrs, [:prayer_request_id, :user_id])
    |> validate_required([:prayer_request_id, :user_id])
    |> unique_constraint([:prayer_request_id, :user_id])
  end
end
