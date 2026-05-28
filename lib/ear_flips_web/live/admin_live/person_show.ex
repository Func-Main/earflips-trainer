defmodule EarFlipsWeb.AdminLive.PersonShow do
  use EarFlipsWeb, :live_view

  alias EarFlips.Catalog
  alias EarFlips.Presence.Crafter

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    person = Catalog.get_person!(socket.assigns.current_scope, id)

    can_manage_access =
      Catalog.can_manage_person_authorizations?(socket.assigns.current_scope, person)

    authorizations =
      if can_manage_access,
        do: Catalog.list_person_authorizations(socket.assigns.current_scope, person),
        else: []

    {:ok,
     socket
     |> assign(:page_title, person.name)
     |> assign(:person, person)
     |> assign(
       :can_author_person,
       Catalog.can_author_person?(socket.assigns.current_scope, person)
     )
     |> assign(:can_manage_access, can_manage_access)
     |> assign(:authorizations, authorizations)
     |> assign(:presence_craft_loading, false)
     |> assign(:presence_craft_error, nil)
     |> assign(:presence_craft_preview, nil)
     |> assign(:presence_craft_form, nil)
     |> assign(:access_form, to_form(%{"email" => "", "role" => "viewer"}, as: :access))}
  end

  @impl true
  def handle_event("grant_access", %{"access" => access_params}, socket) do
    case Catalog.grant_person_authorization(
           socket.assigns.current_scope,
           socket.assigns.person,
           access_params
         ) do
      {:ok, _authorization} ->
        {:noreply,
         socket
         |> put_flash(:info, "Access updated.")
         |> assign(
           :authorizations,
           Catalog.list_person_authorizations(socket.assigns.current_scope, socket.assigns.person)
         )
         |> assign(:access_form, to_form(%{"email" => "", "role" => "viewer"}, as: :access))}

      {:error, :user_not_found} ->
        {:noreply, put_flash(socket, :error, "No user exists with that email.")}

      {:error, :super_admin} ->
        {:noreply, put_flash(socket, :error, "Super admins do not need person access rows.")}

      {:error, %Ecto.Changeset{}} ->
        {:noreply, put_flash(socket, :error, "Could not update access.")}
    end
  end

  def handle_event("revoke_access", %{"id" => authorization_id}, socket) do
    {:ok, _authorization} =
      Catalog.revoke_person_authorization(
        socket.assigns.current_scope,
        socket.assigns.person,
        authorization_id
      )

    {:noreply,
     assign(
       socket,
       :authorizations,
       Catalog.list_person_authorizations(socket.assigns.current_scope, socket.assigns.person)
     )}
  end

  def handle_event("craft_presence", _params, socket) do
    if socket.assigns.can_author_person do
      scope = socket.assigns.current_scope
      person = socket.assigns.person

      {:noreply,
       socket
       |> assign(:presence_craft_loading, true)
       |> assign(:presence_craft_error, nil)
       |> assign(:presence_craft_preview, nil)
       |> assign(:presence_craft_form, nil)
       |> start_async(:craft_presence, fn -> Crafter.craft(scope, person) end)}
    else
      {:noreply, put_flash(socket, :error, "You do not have author access for this person.")}
    end
  end

  def handle_event(
        "apply_presence_craft",
        %{"presence_craft" => %{"presence" => presence}},
        socket
      ) do
    presence = Crafter.normalize_presence(presence)

    cond do
      not socket.assigns.can_author_person ->
        {:noreply, put_flash(socket, :error, "You do not have author access for this person.")}

      presence == "" ->
        {:noreply, put_flash(socket, :error, "Presence draft cannot be blank.")}

      true ->
        case Catalog.update_person(socket.assigns.current_scope, socket.assigns.person, %{
               presence: presence
             }) do
          {:ok, person} ->
            {:noreply,
             socket
             |> assign(:person, person)
             |> assign(:presence_craft_preview, nil)
             |> assign(:presence_craft_form, nil)
             |> put_flash(:info, "Presence updated.")}

          {:error, %Ecto.Changeset{}} ->
            {:noreply, put_flash(socket, :error, "Could not update Presence.")}
        end
    end
  end

  @impl true
  def handle_async(:craft_presence, {:ok, {:ok, presence}}, socket) do
    {:noreply,
     socket
     |> assign(:presence_craft_loading, false)
     |> assign(:presence_craft_error, nil)
     |> assign(:presence_craft_preview, presence)
     |> assign(:presence_craft_form, presence_craft_form(presence))}
  end

  def handle_async(:craft_presence, {:ok, {:error, reason}}, socket) do
    {:noreply,
     socket
     |> assign(:presence_craft_loading, false)
     |> assign(:presence_craft_error, presence_craft_error(reason))}
  end

  def handle_async(:craft_presence, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:presence_craft_loading, false)
     |> assign(:presence_craft_error, "Presence crafting failed before a draft was returned.")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:people}>
      <nav aria-label="Breadcrumb" class="mb-3 text-sm text-base-content/60">
        <ol class="flex flex-wrap items-center gap-1.5">
          <li>
            <.link
              navigate={~p"/people"}
              class="rounded px-1.5 py-1 font-medium transition-colors hover:bg-base-200 hover:text-base-content"
            >
              People
            </.link>
          </li>
          <li class="text-base-content/35">/</li>
          <li class="font-medium text-base-content/80" aria-current="page">{@person.name}</li>
        </ol>
      </nav>

      <.header>
        {@person.name}
        <:subtitle>{@person.slug}</:subtitle>
        <:actions>
          <.link
            navigate={~p"/people/#{@person.id}/edit"}
            class="inline-flex items-center gap-1.5 rounded bg-base-content px-3 py-2 text-sm font-medium text-base-100 transition-opacity hover:opacity-90"
          >
            <.icon name="hero-pencil-square" class="size-4" /> Edit
          </.link>
        </:actions>
      </.header>

      <section
        id="person-conversation-actions"
        class="mt-5 rounded border border-base-content/10 bg-base-100 p-5"
      >
        <h2 class="text-lg font-semibold text-base-content">Conversation with {@person.name}</h2>
        <div class="mt-4 grid gap-3 md:grid-cols-2">
          <.link
            :if={@can_author_person}
            id="person-create-conversation"
            navigate={~p"/people/#{@person.slug}/train"}
            class="rounded border border-base-content/20 p-4 transition-colors hover:bg-base-200"
          >
            <span class="flex items-center gap-2 text-sm font-semibold">
              <.icon name="hero-academic-cap" class="size-4" /> Train {@person.name}
            </span>
            <span class="mt-2 block text-sm text-base-content/60">
              Walk through flashcards for values, social views, and style.
            </span>
          </.link>
          <.link
            id="person-test-conversation"
            navigate={~p"/voice-sessions/test?person_id=#{@person.id}&mode=test"}
            class="rounded border border-base-content/20 p-4 transition-colors hover:bg-base-200"
          >
            <span class="flex items-center gap-2 text-sm font-semibold">
              <.icon name="hero-play" class="size-4" /> Test user conversation
            </span>
            <span class="mt-2 block text-sm text-base-content/60">
              Test how this personality responds in a normal user conversation.
            </span>
          </.link>
        </div>
      </section>

      <div class="grid gap-6 lg:grid-cols-[1fr_22rem]">
        <section class="space-y-6">
          <div class="rounded border border-base-content/10 bg-base-100 p-5">
            <h2 class="flex items-center gap-2 text-sm font-semibold uppercase text-base-content/60">
              <.icon name="hero-identification" class="size-4 text-base-content/40" /> Profile
            </h2>
            <dl class="mt-4 grid gap-4 sm:grid-cols-2">
              <div>
                <dt class="text-xs uppercase text-base-content/50">Role</dt>
                <dd class="mt-1 font-medium">{@person.role}</dd>
              </div>
              <div>
                <dt class="text-xs uppercase text-base-content/50">Status</dt>
                <dd class="mt-1 font-medium">{if @person.active, do: "Active", else: "Inactive"}</dd>
              </div>
              <div class="sm:col-span-2">
                <dt class="text-xs uppercase text-base-content/50">Bio</dt>
                <dd class="mt-1 text-base-content/80">{@person.bio || "No bio yet."}</dd>
              </div>
              <div id="person-profile-presence" class="sm:col-span-2">
                <div class="flex flex-wrap items-center justify-between gap-3">
                  <dt class="text-xs uppercase text-base-content/50">Presence</dt>
                  <button
                    :if={@can_author_person}
                    id="presence-craft-button"
                    type="button"
                    phx-click="craft_presence"
                    disabled={@presence_craft_loading}
                    class={[
                      "inline-flex items-center gap-2 rounded border border-base-content/20 px-3 py-2 text-sm font-medium transition-colors hover:bg-base-200",
                      @presence_craft_loading && "cursor-wait opacity-70"
                    ]}
                  >
                    <span
                      :if={@presence_craft_loading}
                      id="presence-craft-spinner"
                      class="size-4 animate-spin rounded-full border-2 border-base-content/20 border-t-base-content"
                    >
                    </span>
                    <.icon :if={!@presence_craft_loading} name="hero-sparkles" class="size-4" />
                    {if @presence_craft_loading, do: "Crafting...", else: "Craft Presence"}
                  </button>
                </div>
                <dd class="mt-1 text-base-content/80">
                  <span class="block whitespace-pre-wrap">{presence_display(@person.presence)}</span>
                </dd>

                <p
                  :if={@presence_craft_error}
                  id="presence-craft-error"
                  class="mt-4 rounded border border-error/20 bg-error/10 px-3 py-2 text-sm text-error"
                >
                  {@presence_craft_error}
                </p>

                <.form
                  :if={@presence_craft_form}
                  for={@presence_craft_form}
                  id="presence-craft-preview-form"
                  phx-submit="apply_presence_craft"
                  class="mt-5 space-y-4"
                >
                  <.input
                    field={@presence_craft_form[:presence]}
                    type="textarea"
                    label="Draft Presence"
                    rows="18"
                  />
                  <div class="flex gap-3">
                    <.button id="presence-craft-apply" class="btn btn-primary">
                      Apply Presence
                    </.button>
                  </div>
                </.form>
              </div>
            </dl>
          </div>

          <div class="rounded border border-base-content/10 bg-base-100 p-5">
            <h2 class="flex items-center gap-2 text-sm font-semibold uppercase text-base-content/60">
              <.icon name="hero-circle-stack" class="size-4 text-base-content/40" /> Memory
            </h2>
            <p class="mt-3 text-sm text-base-content/70">
              Honcho memory inspection will appear here once the Honcho client is connected.
            </p>
            <.link
              navigate={~p"/memory?person_id=#{@person.id}"}
              class="mt-4 inline-flex rounded bg-base-content px-3 py-2 text-sm font-medium text-base-100 hover:opacity-90"
            >
              Inspect memory
            </.link>
          </div>

          <div :if={@can_manage_access} class="rounded border border-base-content/10 bg-base-100 p-5">
            <h2 class="flex items-center gap-2 text-sm font-semibold uppercase text-base-content/60">
              <.icon name="hero-key" class="size-4 text-base-content/40" /> Access
            </h2>
            <.form
              for={@access_form}
              id="person-access-form"
              phx-submit="grant_access"
              class="mt-4 grid gap-3 sm:grid-cols-[1fr_10rem_auto]"
            >
              <.input field={@access_form[:email]} type="email" label="User email" required />
              <.input
                field={@access_form[:role]}
                type="select"
                label="Role"
                options={[
                  {"Owner", "owner"},
                  {"Author", "author"},
                  {"Tester", "tester"},
                  {"Viewer", "viewer"}
                ]}
              />
              <div class="fieldset mb-2">
                <label class="fieldset-label invisible">Action</label>
                <.button class="btn btn-primary -mt-0.5 w-full">Grant</.button>
              </div>
            </.form>

            <div class="mt-5 overflow-hidden rounded border border-base-content/10">
              <table class="w-full text-left text-sm">
                <thead class="bg-base-200/60 text-xs uppercase text-base-content/60">
                  <tr>
                    <th class="px-3 py-2 font-semibold">User</th>
                    <th class="px-3 py-2 font-semibold">Role</th>
                    <th class="w-24 px-3 py-2 font-semibold">Action</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-base-content/10">
                  <tr :if={@authorizations == []}>
                    <td colspan="3" class="px-3 py-6 text-center text-base-content/60">
                      No per-person access rows.
                    </td>
                  </tr>
                  <tr
                    :for={authorization <- @authorizations}
                    id={"person-authorization-#{authorization.id}"}
                  >
                    <td class="px-3 py-2">{authorization.user.email}</td>
                    <td class="px-3 py-2 capitalize">{authorization.role}</td>
                    <td class="px-3 py-2">
                      <button
                        type="button"
                        phx-click="revoke_access"
                        phx-value-id={authorization.id}
                        class="text-sm text-error hover:underline"
                      >
                        Revoke
                      </button>
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
          </div>
        </section>

        <aside class="space-y-6">
          <div class="rounded border border-base-content/10 bg-base-100 p-5">
            <h2 class="flex items-center gap-2 text-sm font-semibold uppercase text-base-content/60">
              <.icon name="hero-finger-print" class="size-4 text-base-content/40" /> External IDs
            </h2>
            <dl class="mt-4 space-y-4">
              <div>
                <dt class="text-xs uppercase text-base-content/50">Honcho person ID</dt>
                <dd class="mt-1 break-all font-mono text-sm">
                  {EarFlipsWeb.AdminLive.Formatting.compact_id(@person.honcho_person_id)}
                </dd>
              </div>
              <div>
                <dt class="text-xs uppercase text-base-content/50">ElevenLabs voice ID</dt>
                <dd class="mt-1 break-all font-mono text-sm">
                  {EarFlipsWeb.AdminLive.Formatting.compact_id(@person.voice_id)}
                </dd>
              </div>
              <div>
                <dt class="text-xs uppercase text-base-content/50">ElevenLabs Speech Engine ID</dt>
                <dd class="mt-1 break-all font-mono text-sm">
                  {EarFlipsWeb.AdminLive.Formatting.compact_id(@person.speech_engine_id)}
                </dd>
              </div>
              <div>
                <dt class="text-xs uppercase text-base-content/50">Metadata</dt>
                <dd class="mt-1 font-mono text-sm">
                  {EarFlipsWeb.AdminLive.Formatting.map_size_label(@person.metadata)}
                </dd>
              </div>
            </dl>
          </div>
        </aside>
      </div>
    </Layouts.app>
    """
  end

  defp presence_craft_form(presence) do
    to_form(%{"presence" => presence}, as: :presence_craft)
  end

  defp presence_craft_error(:no_training_answers) do
    "No guided training answers are available for this person yet."
  end

  defp presence_craft_error(:missing_config), do: "OpenAI is not configured."
  defp presence_craft_error(:empty_presence), do: "The model returned an empty Presence draft."

  defp presence_craft_error(reason) do
    "Could not craft Presence: #{inspect(reason)}"
  end

  defp presence_display(presence) do
    case Crafter.normalize_presence(presence) do
      "" -> "No presence profile yet."
      presence -> presence
    end
  end
end
