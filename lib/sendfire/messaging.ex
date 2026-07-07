defmodule Sendfire.Messaging do
  @moduledoc """
  The Messaging context: direct messages between users.
  """

  import Ecto.Query, warn: false

  alias Sendfire.Accounts.User
  alias Sendfire.Messaging.Message
  alias Sendfire.Missions
  alias Sendfire.Missions.MissionaryProfile
  alias Sendfire.Repo

  def get_message!(id) do
    Repo.one!(
      from(m in Message,
        where: m.id == ^id and is_nil(m.deleted_at),
        preload: [:sender, :recipient]
      )
    )
  end

  def change_message(%Message{} = message, attrs \\ %{}) do
    Message.changeset(message, attrs)
  end

  @doc """
  Whether the sender may message the recipient, mirroring Laravel
  `Message::canSendMessage/2` + `User::canReceiveMessagesFrom/1`.
  """
  def can_send_message?(%User{} = sender, %User{} = recipient) do
    cond do
      User.admin?(sender) ->
        true

      sender.id == recipient.id ->
        false

      User.missionary?(recipient) ->
        case Missions.get_profile_by_user(recipient) do
          %MissionaryProfile{} = profile ->
            profile.accepting_messages and MissionaryProfile.visible_to?(profile, sender) and
              recipient.is_active and sender.is_active

          nil ->
            recipient.is_active and sender.is_active
        end

      true ->
        recipient.is_active and sender.is_active
    end
  end

  @doc "Create a message. Handles parent/thread inheritance like the Laravel store action."
  def send_message(%User{} = sender, %User{} = recipient, params) do
    {parent_id, thread_id} = resolve_parent_thread(sender, recipient, params["parent_id"])

    %Message{}
    |> Message.changeset(%{
      "subject" => params["subject"],
      "content" => params["content"],
      "type" => params["type"] || "direct",
      "sender_id" => sender.id,
      "recipient_id" => recipient.id,
      "parent_id" => parent_id,
      "thread_id" => thread_id
    })
    |> Repo.insert()
  end

  defp resolve_parent_thread(_sender, _recipient, nil), do: {nil, nil}
  defp resolve_parent_thread(_sender, _recipient, ""), do: {nil, nil}

  defp resolve_parent_thread(sender, recipient, parent_id) do
    parent = Repo.get(Message, parent_id)

    if parent && sender.id in [parent.sender_id, parent.recipient_id] &&
         recipient.id in [parent.sender_id, parent.recipient_id] do
      {parent.id, parent.thread_id}
    else
      {nil, nil}
    end
  end

  @doc "Reply to a message, mirroring Laravel `Message#reply`."
  def reply_to_message(%Message{} = message, %User{} = sender, content, subject \\ nil) do
    subject =
      if subject in [nil, "", "0"], do: "Re: #{message.subject}", else: subject

    %Message{}
    |> Message.changeset(%{
      "sender_id" => sender.id,
      "recipient_id" => message.sender_id,
      "subject" => subject,
      "content" => content,
      "type" => message.type,
      "parent_id" => message.parent_id || message.id,
      "thread_id" => message.thread_id
    })
    |> Repo.insert()
  end

  def update_message(%Message{} = message, params) do
    message
    |> Message.changeset(Map.take(params, ["subject", "content", "type"]))
    |> Repo.update()
  end

  @doc "Soft delete a message."
  def delete_message(%Message{} = message) do
    message
    |> Ecto.Changeset.change(deleted_at: DateTime.utc_now(:second))
    |> Repo.update()
  end

  def mark_as_read(%Message{} = message) do
    message
    |> Ecto.Changeset.change(
      is_read: true,
      read_at: DateTime.utc_now(:second),
      status: "read"
    )
    |> Repo.update()
  end

  def mark_as_unread(%Message{} = message) do
    message
    |> Ecto.Changeset.change(is_read: false, read_at: nil, status: "delivered")
    |> Repo.update()
  end

  def toggle_star(%Message{} = message) do
    message
    |> Ecto.Changeset.change(is_starred: !message.is_starred)
    |> Repo.update()
  end

  def toggle_archive(%Message{} = message) do
    if message.is_archived do
      message
      |> Ecto.Changeset.change(is_archived: false, status: "delivered")
      |> Repo.update()
    else
      message
      |> Ecto.Changeset.change(is_archived: true, status: "archived")
      |> Repo.update()
    end
  end

  def mark_all_read(%User{} = user) do
    Repo.update_all(
      from(m in Message,
        where: m.recipient_id == ^user.id and m.is_read == false and is_nil(m.deleted_at)
      ),
      set: [is_read: true, read_at: DateTime.utc_now(:second), status: "read"]
    )
  end

  @doc """
  List messages for a user's mailbox. Options: "filter" (inbox|sent|starred|
  archived|unread), "type", "search", "page".
  """
  def list_messages(%User{} = user, opts \\ %{}) do
    page = to_int(opts["page"] || 1)
    per_page = 20

    query =
      from(m in Message,
        where: (m.sender_id == ^user.id or m.recipient_id == ^user.id) and is_nil(m.deleted_at),
        order_by: [desc: m.inserted_at],
        preload: [:sender, :recipient]
      )

    query =
      case opts["filter"] || "inbox" do
        "inbox" -> from(m in query, where: m.recipient_id == ^user.id and m.is_archived == false)
        "sent" -> from(m in query, where: m.sender_id == ^user.id)
        "starred" -> from(m in query, where: m.is_starred == true)
        "archived" -> from(m in query, where: m.is_archived == true)
        "unread" -> from(m in query, where: m.recipient_id == ^user.id and m.is_read == false)
        _ -> query
      end

    query =
      case opts["type"] do
        nil -> query
        "" -> query
        type -> from(m in query, where: m.type == ^type)
      end

    query =
      case opts["search"] do
        nil ->
          query

        "" ->
          query

        search ->
          term = "%#{String.trim(search)}%"
          from(m in query, where: like(m.subject, ^term) or like(m.content, ^term))
      end

    total = query |> exclude(:order_by) |> exclude(:preload) |> Repo.aggregate(:count)

    entries =
      query
      |> limit(^per_page)
      |> offset(^((page - 1) * per_page))
      |> Repo.all()

    %{
      entries: entries,
      page: page,
      per_page: per_page,
      total: total,
      total_pages: max(ceil(total / per_page), 1)
    }
  end

  @doc "Number of messages per thread for the given thread ids."
  def thread_counts(thread_ids) when is_list(thread_ids) do
    thread_ids = thread_ids |> Enum.reject(&is_nil/1) |> Enum.uniq()

    if thread_ids == [] do
      %{}
    else
      Repo.all(
        from(m in Message,
          where: m.thread_id in ^thread_ids and is_nil(m.deleted_at),
          group_by: m.thread_id,
          select: {m.thread_id, count(m.id)}
        )
      )
      |> Map.new()
    end
  end

  def unread_count(%User{} = user) do
    Repo.aggregate(
      from(m in Message,
        where: m.recipient_id == ^user.id and m.is_read == false and is_nil(m.deleted_at)
      ),
      :count
    )
  end

  @doc "Recent non-archived messages involving the user (dashboards)."
  def recent_messages(%User{} = user, limit \\ 5) do
    Repo.all(
      from(m in Message,
        where:
          (m.sender_id == ^user.id or m.recipient_id == ^user.id) and m.is_archived == false and
            is_nil(m.deleted_at),
        order_by: [desc: m.inserted_at],
        limit: ^limit,
        preload: [:sender, :recipient]
      )
    )
  end

  def starred_count(%User{} = user) do
    Repo.aggregate(
      from(m in Message,
        where: m.recipient_id == ^user.id and m.is_starred == true and is_nil(m.deleted_at)
      ),
      :count
    )
  end

  @doc "Messages in the same thread visible to the user."
  def conversation_thread(%Message{thread_id: nil} = message, _user) do
    [Repo.preload(message, [:sender, :recipient])]
  end

  def conversation_thread(%Message{} = message, %User{} = user) do
    query =
      from(m in Message,
        where: m.thread_id == ^message.thread_id and is_nil(m.deleted_at),
        order_by: [asc: m.inserted_at],
        preload: [:sender, :recipient]
      )

    query =
      if User.admin?(user) do
        query
      else
        from(m in query, where: m.sender_id == ^user.id or m.recipient_id == ^user.id)
      end

    Repo.all(query)
  end

  @doc "Whether the user may edit the message (sender, unread, within 15 minutes)."
  def can_edit?(%Message{} = message, %User{} = user) do
    message.sender_id == user.id and not message.is_read and
      DateTime.diff(DateTime.utc_now(), message.inserted_at, :minute) <= 15
  end

  ## Admin

  def admin_list_messages(opts \\ %{}) do
    page = to_int(opts["page"] || 1)
    per_page = 20

    query =
      from(m in Message,
        order_by: [desc: m.inserted_at],
        preload: [:sender, :recipient]
      )

    query =
      case opts["search"] do
        nil ->
          query

        "" ->
          query

        search ->
          term = "%#{String.trim(search)}%"
          from(m in query, where: like(m.subject, ^term) or like(m.content, ^term))
      end

    total = query |> exclude(:order_by) |> exclude(:preload) |> Repo.aggregate(:count)

    entries =
      query
      |> limit(^per_page)
      |> offset(^((page - 1) * per_page))
      |> Repo.all()

    %{
      entries: entries,
      page: page,
      per_page: per_page,
      total: total,
      total_pages: max(ceil(total / per_page), 1)
    }
  end

  def count_messages do
    Repo.aggregate(from(m in Message, where: is_nil(m.deleted_at)), :count)
  end

  defp to_int(value) when is_integer(value), do: max(value, 1)

  defp to_int(value) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} when n >= 1 -> n
      _ -> 1
    end
  end

  defp to_int(_), do: 1
end
