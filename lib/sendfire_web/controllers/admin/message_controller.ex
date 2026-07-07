defmodule SendfireWeb.Admin.MessageController do
  use SendfireWeb, :controller

  alias Sendfire.Messaging

  def index(conn, params) do
    messages = Messaging.admin_list_messages(params)

    render(conn, :index,
      page_title: "Manage Messages",
      messages: messages,
      filters: params,
      params: params
    )
  end

  def show(conn, %{"id" => id}) do
    message = Messaging.get_message!(id)

    render(conn, :show,
      page_title: "Message",
      message: message
    )
  end

  def delete(conn, %{"id" => id}) do
    message = Messaging.get_message!(id)
    {:ok, _} = Messaging.delete_message(message)

    conn
    |> put_flash(:success, "Message deleted successfully.")
    |> redirect(to: ~p"/admin/messages")
  end
end
