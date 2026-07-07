defmodule Sendfire.Social.Follow do
  use Ecto.Schema
  import Ecto.Changeset

  schema "follows" do
    field(:followable_type, :string)
    field(:followable_id, :integer)
    field(:notifications_enabled, :boolean, default: true)

    belongs_to(:user, Sendfire.Accounts.User)

    timestamps(type: :utc_datetime)
  end

  def changeset(follow, attrs) do
    follow
    |> cast(attrs, [:user_id, :followable_type, :followable_id, :notifications_enabled])
    |> validate_required([:user_id, :followable_type, :followable_id])
    |> unique_constraint([:user_id, :followable_type, :followable_id],
      name: :unique_user_followable
    )
  end
end
