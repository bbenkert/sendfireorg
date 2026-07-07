defmodule SendfireWeb.MessageController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts
  alias Sendfire.Messaging
  alias Sendfire.Messaging.Message

  @message_types [
    {"direct", "Direct Message"},
    {"encouragement", "Words of Encouragement"},
    {"partnership", "Partnership Inquiry"},
    {"prayer_request", "Prayer Request"}
  ]

  def index(conn, params) do
    user = conn.assigns.current_scope.user
    filter = params["filter"] || "inbox"

    messages = Messaging.list_messages(user, params)
    thread_counts = Messaging.thread_counts(Enum.map(messages.entries, & &1.thread_id))

    render(conn, :index,
      page_title: "Messages",
      messages: messages,
      filter: filter,
      type: params["type"],
      search: params["search"],
      thread_counts: thread_counts,
      unread_count: Messaging.unread_count(user),
      starred_count: Messaging.starred_count(user),
      params: params
    )
  end

  def mark_all_read(conn, _params) do
    user = conn.assigns.current_scope.user
    Messaging.mark_all_read(user)

    conn
    |> put_flash(:success, "All messages marked as read.")
    |> redirect(to: ~p"/messages")
  end

  def new(conn, params) do
    user = conn.assigns.current_scope.user
    recipient_param = params["recipient"] || params["to"]

    recipient =
      case recipient_param do
        nil ->
          nil

        value ->
          case Integer.parse(to_string(value)) do
            {id, _} -> Accounts.get_user!(id)
            _ -> nil
          end
      end

    cond do
      recipient_param != nil and recipient == nil ->
        not_found(conn)

      recipient != nil and not Messaging.can_send_message?(user, recipient) ->
        forbidden(conn)

      true ->
        render(conn, :new,
          page_title: "New Message",
          recipient: recipient,
          message_types: @message_types,
          old: %{}
        )
    end
  end

  def create(conn, params) do
    user = conn.assigns.current_scope.user

    recipient =
      case Integer.parse(to_string(params["recipient_id"] || "")) do
        {id, _} -> Sendfire.Repo.get(Sendfire.Accounts.User, id)
        _ -> nil
      end

    cond do
      recipient == nil ->
        not_found(conn)

      not Messaging.can_send_message?(user, recipient) ->
        forbidden(conn)

      true ->
        case Messaging.send_message(user, recipient, params) do
          {:ok, message} ->
            conn
            |> put_flash(:success, "Message sent successfully!")
            |> redirect(to: ~p"/messages/#{message}")

          {:error, _changeset} ->
            conn
            |> put_status(422)
            |> render(:new,
              page_title: "New Message",
              recipient: recipient,
              message_types: @message_types,
              old: params
            )
        end
    end
  end

  def show(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    if Message.can_be_viewed_by?(message, user) do
      message =
        if message.recipient_id == user.id and not message.is_read do
          {:ok, m} = Messaging.mark_as_read(message)
          Sendfire.Repo.preload(m, [:sender, :recipient])
        else
          message
        end

      thread = Messaging.conversation_thread(message, user)

      render(conn, :show,
        page_title: message.subject,
        message: message,
        thread: thread
      )
    else
      forbidden(conn)
    end
  end

  def edit(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    if Messaging.can_edit?(message, user) do
      render(conn, :edit,
        page_title: "Edit Message",
        message: message,
        message_types: @message_types,
        old: %{}
      )
    else
      forbidden(conn)
    end
  end

  def update(conn, %{"id" => id} = params) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    if Messaging.can_edit?(message, user) do
      case Messaging.update_message(message, params) do
        {:ok, message} ->
          conn
          |> put_flash(:success, "Message updated successfully!")
          |> redirect(to: ~p"/messages/#{message}")

        {:error, _changeset} ->
          conn
          |> put_status(422)
          |> render(:edit,
            page_title: "Edit Message",
            message: message,
            message_types: @message_types,
            old: params
          )
      end
    else
      forbidden(conn)
    end
  end

  def delete(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    if message.sender_id == user.id or message.recipient_id == user.id or
         Sendfire.Accounts.User.admin?(user) do
      {:ok, _} = Messaging.delete_message(message)

      conn
      |> put_flash(:success, "Message deleted successfully!")
      |> redirect(to: ~p"/messages")
    else
      forbidden(conn)
    end
  end

  def toggle_read(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    if Message.can_be_viewed_by?(message, user) do
      {:ok, message} =
        if message.is_read,
          do: Messaging.mark_as_unread(message),
          else: Messaging.mark_as_read(message)

      json(conn, %{success: true, is_read: message.is_read})
    else
      conn |> put_status(403) |> json(%{error: "Forbidden"})
    end
  end

  def toggle_star(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    if Message.can_be_viewed_by?(message, user) do
      {:ok, message} = Messaging.toggle_star(message)
      json(conn, %{success: true, is_starred: message.is_starred})
    else
      conn |> put_status(403) |> json(%{error: "Forbidden"})
    end
  end

  def toggle_archive(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    if Message.can_be_viewed_by?(message, user) do
      {:ok, message} = Messaging.toggle_archive(message)
      json(conn, %{success: true, is_archived: message.is_archived})
    else
      conn |> put_status(403) |> json(%{error: "Forbidden"})
    end
  end

  def reply(conn, %{"id" => id} = params) do
    user = conn.assigns.current_scope.user
    message = Messaging.get_message!(id)

    cond do
      not Message.can_be_viewed_by?(message, user) ->
        forbidden(conn)

      message.sender == nil or not Messaging.can_send_message?(user, message.sender) ->
        conn
        |> put_flash(:error, "You cannot reply to this user.")
        |> redirect(to: ~p"/messages/#{message}")

      params["content"] in [nil, ""] ->
        conn
        |> put_flash(:error, "Reply content is required.")
        |> redirect(to: ~p"/messages/#{message}")

      true ->
        {:ok, reply} =
          Messaging.reply_to_message(message, user, params["content"], params["subject"])

        conn
        |> put_flash(:success, "Reply sent successfully!")
        |> redirect(to: ~p"/messages/#{reply}")
    end
  end

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> put_view(html: SendfireWeb.ErrorHTML)
    |> render(:"404")
  end

  defp forbidden(conn) do
    conn
    |> put_status(:forbidden)
    |> put_view(html: SendfireWeb.ErrorHTML)
    |> render(:"403")
  end
end
