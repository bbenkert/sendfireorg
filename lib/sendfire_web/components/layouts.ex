defmodule SendfireWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use SendfireWeb, :html

  embed_templates("layouts/*")

  @doc """
  The main application layout: navigation bar, optional page header,
  flash messages, page content, and the site footer. Mirrors the Laravel
  `layouts.app` + `layouts.navigation` blades.
  """
  attr(:flash, :map, required: true, doc: "the map of flash messages")

  attr(:current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"
  )

  slot(:header)
  slot(:inner_block, required: true)

  def app(assigns) do
    ~H"""
    <div class="min-h-screen bg-gray-100">
      <.navigation current_scope={@current_scope} />

      <header :if={@header != []} class="bg-white shadow-sm">
        <div class="max-w-7xl mx-auto py-6 px-4 sm:px-6 lg:px-8">
          {render_slot(@header)}
        </div>
      </header>

      <main>
        <.flash_group flash={@flash} />
        {render_slot(@inner_block)}
      </main>

      <.footer current_scope={@current_scope} />
    </div>
    """
  end

  @doc """
  The guest layout used for authentication pages (login, register, etc.),
  mirroring the Laravel `layouts.guest` blade.
  """
  attr(:flash, :map, required: true)
  attr(:current_scope, :map, default: nil)
  slot(:inner_block, required: true)

  def guest(assigns) do
    ~H"""
    <div class="min-h-screen flex flex-col sm:justify-center items-center pt-6 sm:pt-0 bg-gray-100">
      <div>
        <a href="/">
          <img src={~p"/logonav.png"} alt="SendFire" class="h-16 w-auto" />
        </a>
      </div>

      <div class="w-full sm:max-w-md mt-6 px-6 py-4 bg-white shadow-md overflow-hidden sm:rounded-lg">
        <.flash_group flash={@flash} bare />
        {render_slot(@inner_block)}
      </div>
    </div>
    """
  end

  attr(:current_scope, :map, default: nil)

  def navigation(assigns) do
    ~H"""
    <nav class="bg-white shadow-xs border-b border-gray-100" id="main-nav">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
        <div class="flex justify-between h-16">
          <div class="flex">
            <div class="shrink-0 flex items-center">
              <a href={~p"/"} class="flex items-center group">
                <img src={~p"/navlogo.png"} alt="SendFire" class="h-12 w-auto" />
              </a>
            </div>

            <div class="hidden space-x-8 sm:-my-px sm:ml-10 sm:flex">
              <.nav_link href={~p"/"}>Home</.nav_link>
              <.nav_link href={~p"/about"}>About</.nav_link>
              <.nav_link href={~p"/missionaries"}>Missionaries</.nav_link>
              <.nav_link href={~p"/prayer-requests"}>Prayer Requests</.nav_link>
              <.nav_link :if={user(@current_scope)} href={~p"/dashboard"}>Dashboard</.nav_link>
            </div>
          </div>

          <div :if={user(@current_scope)} class="hidden sm:flex sm:items-center sm:ml-6">
            <div class="relative" id="user-dropdown" data-dropdown>
              <button
                type="button"
                data-dropdown-trigger
                class="inline-flex items-center px-3 py-2 border border-transparent text-sm leading-4 font-medium rounded-md text-gray-500 bg-white hover:text-gray-700 focus:outline-hidden transition ease-in-out duration-150"
              >
                <div>{user(@current_scope).name}</div>
                <div class="ml-1">
                  <svg
                    class="fill-current h-4 w-4"
                    xmlns="http://www.w3.org/2000/svg"
                    viewBox="0 0 20 20"
                  >
                    <path
                      fill-rule="evenodd"
                      d="M5.293 7.293a1 1 0 011.414 0L10 10.586l3.293-3.293a1 1 0 111.414 1.414l-4 4a1 1 0 01-1.414 0l-4-4a1 1 0 010-1.414z"
                      clip-rule="evenodd"
                    />
                  </svg>
                </div>
              </button>

              <div
                data-dropdown-menu
                class="hidden absolute z-50 mt-2 w-48 rounded-md shadow-lg origin-top-right right-0"
              >
                <div class="rounded-md ring-1 ring-black/5 py-1 bg-white">
                  <a
                    href={~p"/profile"}
                    class="block w-full px-4 py-2 text-start text-sm leading-5 text-gray-700 hover:bg-gray-100 focus:outline-hidden focus:bg-gray-100 transition duration-150 ease-in-out"
                  >
                    Profile
                  </a>
                  <.link
                    href={~p"/logout"}
                    method="post"
                    class="block w-full px-4 py-2 text-start text-sm leading-5 text-gray-700 hover:bg-gray-100 focus:outline-hidden focus:bg-gray-100 transition duration-150 ease-in-out"
                  >
                    Log Out
                  </.link>
                </div>
              </div>
            </div>
          </div>

          <div :if={!user(@current_scope)} class="hidden sm:flex sm:items-center sm:space-x-4">
            <a
              href={~p"/login"}
              class="text-gray-500 hover:text-gray-700 px-3 py-2 rounded-md text-sm font-medium transition-colors duration-200"
            >
              Sign In
            </a>
            <a
              href={~p"/register"}
              class="bg-blue-600 hover:bg-blue-700 text-white px-4 py-2 text-sm font-medium rounded-md transition-colors duration-200 focus:outline-hidden focus:ring-2 focus:ring-blue-500 focus:ring-offset-2"
            >
              Get Started
            </a>
          </div>

          <div class="-mr-2 flex items-center sm:hidden">
            <button
              type="button"
              data-mobile-menu-trigger
              class="inline-flex items-center justify-center p-2 rounded-md text-gray-400 hover:text-gray-500 hover:bg-gray-100 focus:outline-hidden focus:bg-gray-100 focus:text-gray-500 transition duration-150 ease-in-out"
            >
              <svg class="h-6 w-6" stroke="currentColor" fill="none" viewBox="0 0 24 24">
                <path
                  data-menu-icon-closed
                  class="inline-flex"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="2"
                  d="M4 6h16M4 12h16M4 18h16"
                />
                <path
                  data-menu-icon-open
                  class="hidden"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                  stroke-width="2"
                  d="M6 18L18 6M6 6l12 12"
                />
              </svg>
            </button>
          </div>
        </div>
      </div>

      <div data-mobile-menu class="hidden sm:hidden">
        <div class="pt-2 pb-3 space-y-1">
          <.responsive_nav_link href={~p"/"}>Home</.responsive_nav_link>
          <.responsive_nav_link href={~p"/about"}>About</.responsive_nav_link>
          <.responsive_nav_link href={~p"/missionaries"}>Missionaries</.responsive_nav_link>
          <.responsive_nav_link href={~p"/prayer-requests"}>Prayer Requests</.responsive_nav_link>
          <.responsive_nav_link :if={user(@current_scope)} href={~p"/dashboard"}>
            Dashboard
          </.responsive_nav_link>
        </div>

        <div :if={user(@current_scope)} class="pt-4 pb-1 border-t border-gray-200">
          <div class="px-4">
            <div class="font-medium text-base text-gray-800">{user(@current_scope).name}</div>
            <div class="font-medium text-sm text-gray-500">{user(@current_scope).email}</div>
          </div>

          <div class="mt-3 space-y-1">
            <.responsive_nav_link href={~p"/profile"}>Profile</.responsive_nav_link>
            <.link
              href={~p"/logout"}
              method="post"
              class="block w-full ps-3 pe-4 py-2 border-l-4 border-transparent text-start text-base font-medium text-gray-600 hover:text-gray-800 hover:bg-gray-50 hover:border-gray-300 focus:outline-hidden focus:text-gray-800 focus:bg-gray-50 focus:border-gray-300 transition duration-150 ease-in-out"
            >
              Log Out
            </.link>
          </div>
        </div>

        <div :if={!user(@current_scope)} class="pt-4 pb-1 border-t border-gray-200">
          <div class="mt-3 space-y-1">
            <.responsive_nav_link href={~p"/login"}>Sign In</.responsive_nav_link>
            <.responsive_nav_link href={~p"/register"}>Get Started</.responsive_nav_link>
          </div>
        </div>
      </div>
    </nav>
    """
  end

  attr(:href, :string, required: true)
  attr(:active, :boolean, default: false)
  slot(:inner_block, required: true)

  defp nav_link(assigns) do
    ~H"""
    <a
      href={@href}
      class={[
        "inline-flex items-center px-1 pt-1 border-b-2 text-sm font-medium leading-5 focus:outline-hidden transition duration-150 ease-in-out",
        if(@active,
          do: "border-indigo-400 text-gray-900 focus:border-indigo-700",
          else:
            "border-transparent text-gray-500 hover:text-gray-700 hover:border-gray-300 focus:text-gray-700 focus:border-gray-300"
        )
      ]}
    >
      {render_slot(@inner_block)}
    </a>
    """
  end

  attr(:href, :string, required: true)
  attr(:active, :boolean, default: false)
  slot(:inner_block, required: true)

  defp responsive_nav_link(assigns) do
    ~H"""
    <a
      href={@href}
      class={[
        "block w-full ps-3 pe-4 py-2 border-l-4 text-start text-base font-medium focus:outline-hidden transition duration-150 ease-in-out",
        if(@active,
          do:
            "border-indigo-400 text-indigo-700 bg-indigo-50 focus:text-indigo-800 focus:bg-indigo-100 focus:border-indigo-700",
          else:
            "border-transparent text-gray-600 hover:text-gray-800 hover:bg-gray-50 hover:border-gray-300 focus:text-gray-800 focus:bg-gray-50 focus:border-gray-300"
        )
      ]}
    >
      {render_slot(@inner_block)}
    </a>
    """
  end

  attr(:current_scope, :map, default: nil)

  defp footer(assigns) do
    ~H"""
    <footer class="bg-white border-t border-gray-200 mt-12">
      <div class="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-8 text-sm text-gray-500">
        <div class="space-y-2">
          <p>&copy; 2026 SendFire. All rights reserved.</p>
          <p class="text-xs sm:text-sm">
            SendFire.org is a Gospel-centered prayer platform built to help believers pray for missionaries, encourage Gospel workers, and stay connected to the mission of Jesus Christ.
          </p>
          <p class="text-xs sm:text-sm font-medium text-gray-600">
            Fueling prayer. Encouraging missionaries. Making Jesus known.
          </p>
          <p class="text-xs sm:text-sm">
            Questions? Contact us at
            <a href="mailto:hello@sendfire.org" class="text-blue-600 hover:text-blue-700">
              hello@sendfire.org
            </a>
          </p>
        </div>

        <div class="mt-6 flex flex-wrap items-center gap-x-6 gap-y-3">
          <a href={~p"/"} class="hover:text-gray-900">Home</a>
          <a href={~p"/about"} class="hover:text-gray-900">About</a>
          <a href={~p"/missionaries"} class="hover:text-gray-900">Missionaries</a>
          <a href={~p"/prayer-requests"} class="hover:text-gray-900">Prayer Requests</a>
          <%= if user(@current_scope) do %>
            <a href={~p"/dashboard"} class="hover:text-gray-900">Dashboard</a>
          <% else %>
            <a href={~p"/login"} class="hover:text-gray-900">Sign In</a>
            <a href={~p"/register"} class="hover:text-gray-900">Get Started</a>
          <% end %>
          <a href={~p"/terms-of-service"} class="hover:text-gray-900">Terms of Service</a>
          <a href={~p"/privacy-policy"} class="hover:text-gray-900">Privacy Policy</a>
        </div>
      </div>
    </footer>
    """
  end

  @flash_styles %{
    "success" => "rounded-md border border-green-200 bg-green-50 px-4 py-3 text-green-800",
    "error" => "rounded-md border border-red-200 bg-red-50 px-4 py-3 text-red-800",
    "alert" => "rounded-md border border-yellow-200 bg-yellow-50 px-4 py-3 text-yellow-800",
    "warning" => "rounded-md border border-yellow-200 bg-yellow-50 px-4 py-3 text-yellow-800",
    "notice" => "rounded-md border border-blue-200 bg-blue-50 px-4 py-3 text-blue-800",
    "status" => "rounded-md border border-green-200 bg-green-50 px-4 py-3 text-green-800",
    "info" => "rounded-md border border-gray-200 bg-gray-50 px-4 py-3 text-gray-700"
  }

  @doc """
  Shows flash messages styled like the Laravel app layout.
  """
  attr(:flash, :map, required: true, doc: "the map of flash messages")
  attr(:bare, :boolean, default: false, doc: "render without the page container wrapper")

  def flash_group(assigns) do
    flash =
      assigns.flash
      |> Enum.filter(fn {_k, v} -> v not in [nil, ""] end)

    assigns = assign(assigns, :messages, flash)

    ~H"""
    <div :if={@messages != []} class={!@bare && "max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 pt-6"}>
      <div class="space-y-3">
        <div :for={{type, message} <- @messages} class={flash_style(type)}>
          {message}
        </div>
      </div>
    </div>
    """
  end

  defp flash_style(type), do: Map.get(@flash_styles, to_string(type), @flash_styles["info"])

  defp user(nil), do: nil
  defp user(scope), do: scope.user
end
