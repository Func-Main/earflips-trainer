defmodule EarFlipsWeb.AdminLive.PersonForm do
  use EarFlipsWeb, :live_view

  alias EarFlips.Catalog
  alias EarFlips.Catalog.Person

  @impl true
  def mount(params, _session, socket) do
    socket =
      case socket.assigns.live_action do
        :new ->
          person = %Person{active: true, metadata: %{}}

          socket
          |> assign(:page_title, "New person")
          |> assign(:person, person)
          |> assign_form(Catalog.change_person(socket.assigns.current_scope, person))

        :edit ->
          person = Catalog.get_person!(socket.assigns.current_scope, params["id"])

          socket
          |> assign(:page_title, "Edit #{person.name}")
          |> assign(:person, person)
          |> assign_form(Catalog.change_person(socket.assigns.current_scope, person))
      end

    {:ok, socket}
  end

  @impl true
  def handle_event("validate", %{"person" => person_params}, socket) do
    changeset =
      socket.assigns.current_scope
      |> Catalog.change_person(socket.assigns.person, person_params)
      |> Map.put(:action, :validate)

    {:noreply, assign_form(socket, changeset)}
  end

  def handle_event("save", %{"person" => person_params}, socket) do
    save_person(socket, socket.assigns.live_action, person_params)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:people}>
      <.header>
        {@page_title}
        <:subtitle>Manage the app-owned personality record.</:subtitle>
      </.header>

      <.form
        for={@form}
        id="person-form"
        phx-change="validate"
        phx-submit="save"
        class="max-w-3xl space-y-5 rounded border border-base-content/10 bg-base-100 p-5"
      >
        <div class="grid gap-4 sm:grid-cols-2">
          <.input field={@form[:name]} type="text" label="Name" required />
          <.input field={@form[:slug]} type="text" label="Slug" required />
          <.input field={@form[:role]} type="text" label="Role" required />
          <.input field={@form[:honcho_person_id]} type="text" label="Honcho person ID" />
          <.input field={@form[:voice_id]} type="text" label="ElevenLabs voice ID" />
          <.input field={@form[:speech_engine_id]} type="text" label="ElevenLabs Speech Engine ID" />
        </div>

        <.input field={@form[:bio]} type="textarea" label="Bio" />
        <.input
          field={@form[:presence]}
          type="textarea"
          label="Presence"
          placeholder="Canonical identity, voice, values, boundaries, examples, and rejected patterns."
        />
        <.input field={@form[:active]} type="checkbox" label="Active" />

        <div class="flex gap-3">
          <.button class="btn btn-primary">Save person</.button>
          <.link
            navigate={if @person.id, do: ~p"/people/#{@person.id}", else: ~p"/people"}
            class="rounded border border-base-content/20 px-4 py-2 text-sm hover:bg-base-200"
          >
            Cancel
          </.link>
        </div>
      </.form>
    </Layouts.app>
    """
  end

  defp save_person(socket, :new, person_params) do
    case Catalog.create_person(socket.assigns.current_scope, person_params) do
      {:ok, person} ->
        {:noreply,
         socket
         |> put_flash(:info, "Person created.")
         |> push_navigate(to: ~p"/people/#{person.id}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  defp save_person(socket, :edit, person_params) do
    case Catalog.update_person(socket.assigns.current_scope, socket.assigns.person, person_params) do
      {:ok, person} ->
        {:noreply,
         socket
         |> put_flash(:info, "Person updated.")
         |> push_navigate(to: ~p"/people/#{person.id}")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  defp assign_form(socket, %Ecto.Changeset{} = changeset) do
    assign(socket, :form, to_form(changeset))
  end
end
