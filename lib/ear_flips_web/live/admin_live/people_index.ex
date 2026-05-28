defmodule EarFlipsWeb.AdminLive.PeopleIndex do
  use EarFlipsWeb, :live_view

  alias EarFlips.Catalog

  @impl true
  def mount(_params, _session, socket) do
    people = Catalog.list_people(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, "People")
     |> assign(:people, people)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:people}>
      <.header>
        People
        <:subtitle>Personalities available to your current admin scope.</:subtitle>
        <:actions>
          <.link
            navigate={~p"/people/new"}
            class="rounded bg-base-content px-3 py-2 text-sm font-medium text-base-100 hover:opacity-90"
          >
            New person
          </.link>
        </:actions>
      </.header>

      <div class="overflow-hidden rounded border border-base-content/10 bg-base-100">
        <table class="w-full table-fixed text-left text-sm">
          <thead class="border-b border-base-content/10 bg-base-200/60 text-xs uppercase text-base-content/60">
            <tr>
              <th class="w-1/4 px-4 py-3 font-semibold">Name</th>
              <th class="w-1/5 px-4 py-3 font-semibold">Slug</th>
              <th class="w-1/5 px-4 py-3 font-semibold">Role</th>
              <th class="w-1/5 px-4 py-3 font-semibold">Honcho person</th>
              <th class="w-24 px-4 py-3 font-semibold">Status</th>
            </tr>
          </thead>
          <tbody id="people-table" class="divide-y divide-base-content/10">
            <tr :if={@people == []}>
              <td colspan="5" class="px-4 py-10 text-center text-base-content/60">
                No people are available for this scope yet.
              </td>
            </tr>
            <tr
              :for={person <- @people}
              id={"person-#{person.id}"}
              phx-click={JS.navigate(~p"/people/#{person.id}")}
              tabindex="0"
              role="link"
              class="cursor-pointer transition-colors hover:bg-base-200/40 focus:bg-base-200/60 focus:outline-none"
            >
              <td class="px-4 py-3 font-medium">
                <.link navigate={~p"/people/#{person.id}"} class="hover:underline">
                  {person.name}
                </.link>
              </td>
              <td class="px-4 py-3 text-base-content/70">{person.slug}</td>
              <td class="px-4 py-3 text-base-content/70">{person.role}</td>
              <td class="px-4 py-3 text-base-content/70">
                {EarFlipsWeb.AdminLive.Formatting.compact_id(person.honcho_person_id)}
              </td>
              <td class="px-4 py-3">
                <span class={[
                  "rounded-full px-2 py-1 text-xs font-medium",
                  person.active && "bg-emerald-100 text-emerald-800",
                  !person.active && "bg-base-200 text-base-content/60"
                ]}>
                  {if person.active, do: "Active", else: "Inactive"}
                </span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </Layouts.app>
    """
  end
end
