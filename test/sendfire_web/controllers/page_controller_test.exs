defmodule SendfireWeb.PageControllerTest do
  use SendfireWeb.ConnCase, async: false

  test "GET / renders the home page", %{conn: conn} do
    conn = get(conn, ~p"/")
    response = html_response(conn, 200)
    assert response =~ "SendFire"
    assert response =~ "Fueling prayer. Encouraging missionaries. Making Jesus known."
  end

  test "GET /about renders the about page", %{conn: conn} do
    conn = get(conn, ~p"/about")
    assert html_response(conn, 200) =~ "SendFire"
  end

  test "GET /terms-of-service renders", %{conn: conn} do
    conn = get(conn, ~p"/terms-of-service")
    assert html_response(conn, 200) =~ "Terms of Service"
  end

  test "GET /privacy-policy renders", %{conn: conn} do
    conn = get(conn, ~p"/privacy-policy")
    assert html_response(conn, 200) =~ "Privacy Policy"
  end
end
