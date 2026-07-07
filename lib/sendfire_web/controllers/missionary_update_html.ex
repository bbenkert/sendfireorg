defmodule SendfireWeb.MissionaryUpdateHTML do
  use SendfireWeb, :html

  embed_templates("missionary_update_html/*")

  @doc "True when the changeset has a visible error on the given field."
  def field_error?(%Ecto.Changeset{action: action} = changeset, field) when not is_nil(action) do
    Keyword.has_key?(changeset.errors, field)
  end

  def field_error?(_changeset, _field), do: false
end
