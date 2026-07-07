defmodule SendfireWeb.ErrorHTML do
  @moduledoc """
  This module is invoked by your endpoint in case of errors on HTML requests.

  See config/config.exs.
  """
  use SendfireWeb, :html

  # Custom error pages live in lib/sendfire_web/controllers/error_html/
  # (403.html.heex, 404.html.heex, 500.html.heex). Embedded templates
  # take precedence over the fallback render/2 below.
  embed_templates("error_html/*")

  # The default is to render a plain text page based on
  # the template name. For example, "404.html" becomes
  # "Not Found".
  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
