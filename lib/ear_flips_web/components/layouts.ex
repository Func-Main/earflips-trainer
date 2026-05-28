defmodule EarFlipsWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use EarFlipsWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://hexdocs.pm/phoenix/scopes.html)"

  attr :active_section, :atom,
    default: nil,
    doc: "the active top-level admin navigation section"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="border-b border-base-content/10 bg-base-100 px-4 sm:px-6 lg:px-8">
      <div class="mx-auto flex min-h-16 max-w-7xl items-center justify-between gap-6">
        <a href={~p"/people"} class="flex items-center gap-3">
          <img
            src={~p"/images/earflips-logo.png"}
            alt="Earflips"
            width="32"
            height="32"
            class="size-8 rounded-full"
          />
          <span class="text-sm font-semibold tracking-wide">Earflips</span>
        </a>

        <nav :if={@current_scope} class="flex items-center gap-1 text-sm">
          <.nav_link navigate={~p"/people"} active={@active_section == :people}>People</.nav_link>
          <.nav_link navigate={~p"/training-content"} active={@active_section == :training_content}>
            Training content
          </.nav_link>
          <.nav_link navigate={~p"/memory"} active={@active_section == :memory}>Memory</.nav_link>
          <.nav_link navigate={~p"/voice-sessions"} active={@active_section == :voice_sessions}>
            Voice sessions
          </.nav_link>
          <.nav_link navigate={~p"/users/settings"} active={@active_section == :account}>
            {@current_scope.user.email}
          </.nav_link>
          <.link
            href={~p"/users/log-out"}
            method="delete"
            class="rounded px-3 py-2 text-base-content/70 hover:bg-base-200 hover:text-base-content"
          >
            Log out
          </.link>
          <.theme_toggle />
        </nav>
      </div>
    </header>

    <main class="px-4 py-8 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-7xl space-y-6">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  attr :active, :boolean, required: true
  attr :rest, :global, include: ~w(href navigate patch method)
  slot :inner_block, required: true

  def nav_link(assigns) do
    ~H"""
    <.link
      {@rest}
      aria-current={@active && "page"}
      class={[
        "rounded px-3 py-2 font-medium transition-colors",
        @active && "bg-base-content text-base-100",
        !@active && "text-base-content/70 hover:bg-base-200 hover:text-base-content"
      ]}
    >
      {render_slot(@inner_block)}
    </.link>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
