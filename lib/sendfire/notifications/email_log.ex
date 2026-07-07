defmodule Sendfire.Notifications.EmailLog do
  use Ecto.Schema
  import Ecto.Changeset

  schema "email_logs" do
    field(:email_type, :string)
    field(:resend_id, :string)
    field(:sent_at, :utc_datetime)
    field(:bounced_at, :utc_datetime)
    field(:complained_at, :utc_datetime)
    field(:delivered_at, :utc_datetime)
    field(:meta, :map, default: %{})

    belongs_to(:user, Sendfire.Accounts.User)

    timestamps(type: :utc_datetime)
  end

  def changeset(email_log, attrs) do
    email_log
    |> cast(attrs, [
      :user_id,
      :email_type,
      :resend_id,
      :sent_at,
      :bounced_at,
      :complained_at,
      :delivered_at,
      :meta
    ])
    |> validate_required([:user_id, :email_type, :resend_id])
    |> unique_constraint(:resend_id)
  end
end
