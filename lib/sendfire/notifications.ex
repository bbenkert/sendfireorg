defmodule Sendfire.Notifications do
  @moduledoc """
  The Notifications context: in-app notifications and email logs.
  """

  import Ecto.Query, warn: false

  alias Sendfire.Accounts.User
  alias Sendfire.Notifications.Notification
  alias Sendfire.Repo

  def create_notification(%User{} = user, type, payload \\ %{}) do
    %Notification{}
    |> Notification.changeset(%{
      user_id: user.id,
      notification_type: type,
      payload: payload
    })
    |> Repo.insert()
  end

  def list_notifications(%User{} = user, limit \\ 20) do
    Repo.all(
      from(n in Notification,
        where: n.user_id == ^user.id,
        order_by: [desc: n.inserted_at],
        limit: ^limit
      )
    )
  end

  def unread_count(%User{} = user) do
    Repo.aggregate(
      from(n in Notification, where: n.user_id == ^user.id and is_nil(n.read_at)),
      :count
    )
  end

  def mark_read(%Notification{} = notification) do
    notification
    |> Ecto.Changeset.change(read_at: DateTime.utc_now(:second))
    |> Repo.update()
  end

  def mark_all_read(%User{} = user) do
    Repo.update_all(
      from(n in Notification, where: n.user_id == ^user.id and is_nil(n.read_at)),
      set: [read_at: DateTime.utc_now(:second)]
    )
  end
end
