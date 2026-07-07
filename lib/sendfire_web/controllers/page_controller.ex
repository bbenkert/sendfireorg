defmodule SendfireWeb.PageController do
  use SendfireWeb, :controller

  alias Sendfire.Missions

  def home(conn, _params) do
    stats = Missions.platform_stats()
    recent_updates = Missions.list_public_updates(6)
    featured_missionaries = Missions.featured_missionaries(3)

    render(conn, :home,
      stats: stats,
      recent_updates: recent_updates,
      featured_missionaries: featured_missionaries
    )
  end

  def about(conn, _params) do
    render(conn, :about, page_title: "About SendFire.org")
  end

  def terms(conn, _params) do
    render(conn, :terms, page_title: "Terms of Service")
  end

  def privacy(conn, _params) do
    render(conn, :privacy, page_title: "Privacy Policy")
  end
end
