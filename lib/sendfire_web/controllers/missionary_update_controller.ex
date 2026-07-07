defmodule SendfireWeb.MissionaryUpdateController do
  use SendfireWeb, :controller

  alias Sendfire.Accounts.User
  alias Sendfire.Missions
  alias Sendfire.Missions.MissionaryUpdate

  def new(conn, _params) do
    user = conn.assigns.current_scope.user

    if User.missionary?(user) do
      render(conn, :new,
        page_title: "New Update",
        changeset: Missions.change_update(%MissionaryUpdate{}),
        old: %{}
      )
    else
      forbidden(conn)
    end
  end

  def create(conn, params) do
    user = conn.assigns.current_scope.user

    attrs = update_attrs(params)

    case Missions.create_update(user, attrs) do
      {:ok, update} ->
        message =
          if MissionaryUpdate.published?(update),
            do: "Update published successfully!",
            else: "Update saved as draft."

        conn
        |> put_flash(:status, message)
        |> redirect(to: ~p"/dashboard/missionary")

      {:error, changeset} ->
        conn
        |> put_status(422)
        |> render(:new, page_title: "New Update", changeset: changeset, old: params)
    end
  end

  def edit(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    update = Missions.get_update!(id)

    if update.user_id == user.id do
      render(conn, :edit,
        page_title: "Edit Update",
        update: update,
        changeset: Missions.change_update(update),
        old: %{}
      )
    else
      forbidden(conn)
    end
  end

  def update(conn, %{"id" => id} = params) do
    user = conn.assigns.current_scope.user
    update = Missions.get_update!(id)

    if update.user_id == user.id do
      attrs = update_attrs(params)

      case Missions.update_update(update, attrs) do
        {:ok, update} ->
          message =
            if MissionaryUpdate.published?(update),
              do: "Update published successfully!",
              else: "Update saved as draft."

          conn
          |> put_flash(:status, message)
          |> redirect(to: ~p"/dashboard/missionary")

        {:error, changeset} ->
          conn
          |> put_status(422)
          |> render(:edit,
            page_title: "Edit Update",
            update: update,
            changeset: changeset,
            old: params
          )
      end
    else
      forbidden(conn)
    end
  end

  def delete(conn, %{"id" => id}) do
    user = conn.assigns.current_scope.user
    update = Missions.get_update!(id)

    if update.user_id == user.id do
      {:ok, _} = Missions.delete_update(update)

      conn
      |> put_flash(:status, "Update deleted successfully.")
      |> redirect(to: ~p"/dashboard/missionary")
    else
      forbidden(conn)
    end
  end

  defp update_attrs(params) do
    %{
      "title" => params["title"],
      "content" => params["content"],
      "update_type" => params["update_type"],
      "status" => params["status"],
      "visibility" => params["visibility"],
      "is_urgent" => params["is_urgent"] in ["1", "true", "on"],
      "tags" => params["tags"]
    }
  end

  defp forbidden(conn) do
    conn
    |> put_status(:forbidden)
    |> put_view(html: SendfireWeb.ErrorHTML)
    |> render(:"403")
  end
end
