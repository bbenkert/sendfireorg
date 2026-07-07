defmodule SendfireWeb.ErrorHTMLTest do
  use SendfireWeb.ConnCase, async: false

  # Bring render_to_string/4 for testing custom views
  import Phoenix.Template, only: [render_to_string: 4]

  test "renders 404.html" do
    assert render_to_string(SendfireWeb.ErrorHTML, "404", "html", []) =~ "Page Not Found"
  end

  test "renders 403.html" do
    assert render_to_string(SendfireWeb.ErrorHTML, "403", "html", []) =~ "Access Denied"
  end

  test "renders 500.html" do
    assert render_to_string(SendfireWeb.ErrorHTML, "500", "html", []) =~ "Server Error"
  end
end
