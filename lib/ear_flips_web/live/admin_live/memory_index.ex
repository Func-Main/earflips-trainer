defmodule EarFlipsWeb.AdminLive.MemoryIndex do
  use EarFlipsWeb, :live_view

  alias EarFlips.Accounts
  alias EarFlips.Catalog
  alias EarFlips.Honcho
  alias EarFlips.Honcho.Client, as: HonchoClient

  @impl true
  def mount(_params, _session, socket) do
    people = Catalog.list_people(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, "Memory")
     |> assign(:people, people)
     |> assign(:selected_person, nil)
     |> assign(:memory_result, :idle)
     |> assign(:peer_card_form, peer_card_form(:idle))}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    selected_person = selected_person(socket.assigns.people, params["person_id"])

    memory_result = inspect_memory(selected_person, socket.assigns.current_scope)
    relationship_result = inspect_relationship(selected_person, socket.assigns.current_scope)

    {:noreply,
     socket
     |> assign(:selected_person, selected_person)
     |> assign(:memory_result, memory_result)
     |> assign(:relationship_result, relationship_result)
     |> assign(:peer_card_form, peer_card_form(memory_result))}
  end

  @impl true
  def handle_event("create_peer", _params, socket) do
    person = socket.assigns.selected_person
    peer_id = default_peer_id(person)

    attrs = %{
      metadata: %{
        source: "ear_flips_admin",
        person_id: person.id,
        person_slug: person.slug,
        person_name: person.name
      }
    }

    case HonchoClient.get_or_create_peer(peer_id, attrs) do
      {:ok, peer} ->
        honcho_person_id = Map.get(peer, "id") || Map.get(peer, :id) || peer_id

        case Catalog.update_person(socket.assigns.current_scope, person, %{
               honcho_person_id: honcho_person_id
             }) do
          {:ok, person} ->
            people = replace_person(socket.assigns.people, person)

            {:noreply,
             socket
             |> put_flash(:info, "Honcho peer created.")
             |> assign(:people, people)
             |> assign(:selected_person, person)
             |> refresh_memory(person)}

          {:error, _changeset} ->
            {:noreply, put_flash(socket, :error, "Could not save the Honcho peer ID.")}
        end

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, create_peer_error(reason))}
    end
  end

  @impl true
  def handle_event("save_peer_card", %{"peer_card" => %{"facts" => facts_text}}, socket) do
    person = socket.assigns.selected_person
    facts = parse_peer_card_facts(facts_text)

    cond do
      is_nil(person) ->
        {:noreply, put_flash(socket, :error, "Select a person before saving a peer card.")}

      length(facts) > 40 ->
        {:noreply, put_flash(socket, :error, "Honcho peer cards support up to 40 facts.")}

      true ->
        case HonchoClient.set_peer_card(person.honcho_person_id, facts) do
          {:ok, _peer_card} ->
            {:noreply,
             socket
             |> put_flash(:info, "Peer card saved.")
             |> refresh_memory(person)}

          {:error, reason} ->
            {:noreply, put_flash(socket, :error, save_peer_card_error(reason))}
        end
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:memory}>
      <.header>
        <span class="inline-flex items-center gap-2">
          <span class="rounded bg-base-200 p-1.5 text-base-content/70">
            <.icon name="hero-circle-stack" class="size-5" />
          </span>
          Memory
        </span>
        <:subtitle>Read-only Honcho memory inspection for scoped people.</:subtitle>
      </.header>

      <div class="grid gap-6 lg:grid-cols-[20rem_1fr]">
        <aside class="rounded border border-base-content/10 bg-base-100 p-4">
          <h2 class="flex items-center gap-2 text-sm font-semibold uppercase text-base-content/60">
            <.icon name="hero-user-group" class="size-4" /> People
          </h2>
          <div class="mt-3 space-y-1">
            <.link
              :for={person <- @people}
              navigate={~p"/memory?person_id=#{person.id}"}
              class={[
                "flex items-center gap-2 rounded px-3 py-2 text-sm transition-colors hover:bg-base-200",
                @selected_person && @selected_person.id == person.id && "bg-base-200 font-medium"
              ]}
            >
              <.icon name="hero-user-circle" class="size-4 text-base-content/50" />
              <span>{person.name}</span>
            </.link>
          </div>
        </aside>

        <section class="rounded border border-base-content/10 bg-base-100 p-6">
          <%= if @selected_person do %>
            <div class="flex flex-col gap-2 sm:flex-row sm:items-start sm:justify-between">
              <div class="flex gap-3">
                <div class="mt-0.5 rounded bg-base-200 p-2 text-base-content/70">
                  <.icon name="hero-sparkles" class="size-5" />
                </div>
                <div>
                  <h2 class="text-lg font-semibold">{@selected_person.name}</h2>
                  <p class="mt-1 text-sm text-base-content/70">
                    Honcho peer:
                    <span class="font-mono">
                      {EarFlipsWeb.AdminLive.Formatting.compact_id(@selected_person.honcho_person_id) ||
                        "not set"}
                    </span>
                  </p>
                </div>
              </div>
              <.link navigate={~p"/people/#{@selected_person.id}"} class="btn btn-sm gap-2">
                <.icon name="hero-identification" class="size-4" /> Person detail
              </.link>
            </div>
            <dl class="mt-6 grid gap-4 sm:grid-cols-3">
              <div class="rounded border border-base-content/10 p-4">
                <dt class="flex items-center gap-2 text-xs uppercase text-base-content/50">
                  <.icon name="hero-circle-stack" class="size-4" /> Master memory
                </dt>
                <dd class="mt-2 text-sm font-medium">{master_status(@memory_result)}</dd>
              </div>
              <div class="rounded border border-base-content/10 p-4">
                <dt class="flex items-center gap-2 text-xs uppercase text-base-content/50">
                  <.icon name="hero-link" class="size-4" /> Relationship memory
                </dt>
                <dd class="mt-2 text-sm font-medium">{relationship_status(@relationship_result)}</dd>
              </div>
              <div class="rounded border border-base-content/10 p-4">
                <dt class="flex items-center gap-2 text-xs uppercase text-base-content/50">
                  <.icon name="hero-pencil-square" class="size-4" /> Mode
                </dt>
                <dd class="mt-2 text-sm font-medium">Peer card editable</dd>
              </div>
            </dl>

            <.relationship_result result={@relationship_result} />

            <div class="mt-6">
              <.memory_result
                result={@memory_result}
                relationship_result={@relationship_result}
                peer_card_form={@peer_card_form}
              />
            </div>
          <% else %>
            <h2 class="text-lg font-semibold">No person selected</h2>
            <p class="mt-2 text-sm text-base-content/70">
              Add or seed a person to inspect memory.
            </p>
          <% end %>
        </section>
      </div>
    </Layouts.app>
    """
  end

  attr :result, :any, required: true
  attr :relationship_result, :any, default: :idle
  attr :peer_card_form, :any, default: nil

  defp memory_result(%{result: {:ok, inspection}} = assigns) do
    master_context = inspection.master_context

    assigns =
      assigns
      |> assign(:context_json, encode_json(master_context))
      |> assign(:peer_card, context_peer_card(master_context))
      |> assign(:representation, context_representation(master_context))

    ~H"""
    <div class="space-y-6">
      <div class="rounded border border-base-content/10">
        <div class="border-b border-base-content/10 px-4 py-3">
          <h3 class="flex items-center gap-2 font-semibold">
            <span class="rounded bg-base-200 p-1 text-base-content/70">
              <.icon name="hero-rectangle-stack" class="size-4" />
            </span>
            Master peer card
          </h3>
          <p class="mt-1 text-sm text-base-content/60">
            Stable identity, traits, preferences, and instructions. Saving replaces the full Honcho peer card.
          </p>
        </div>

        <div class="p-4">
          <.form for={@peer_card_form} id="peer-card-form" phx-submit="save_peer_card">
            <.input
              field={@peer_card_form[:facts]}
              type="textarea"
              label="Peer card facts"
              rows="10"
              placeholder="Name: Abi\nTRAIT: Warm, direct, and playful\nINSTRUCTION: Stay grounded in the user's context"
            />
            <div class="mt-3 flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
              <p class="text-xs text-base-content/60">
                One durable fact per line. Honcho keeps up to 40 facts.
              </p>
              <button type="submit" id="save-peer-card-button" class="btn btn-primary btn-sm gap-2">
                <.icon name="hero-check-circle" class="size-4" /> Save peer card
              </button>
            </div>
          </.form>
        </div>
      </div>

      <div class="grid gap-6 xl:grid-cols-2">
        <div class="rounded border border-base-content/10">
          <div class="border-b border-base-content/10 px-4 py-3">
            <h3 class="flex items-center gap-2 font-semibold">
              <.icon name="hero-clipboard-document-list" class="size-4 text-base-content/60" />
              Current peer card
            </h3>
          </div>
          <div class="p-4">
            <ul :if={@peer_card != []} class="space-y-2 text-sm">
              <li :for={fact <- @peer_card} class="flex gap-2 rounded bg-base-200/70 px-3 py-2">
                <.icon name="hero-sparkles" class="mt-0.5 size-3.5 shrink-0 text-base-content/50" />
                <span>{fact}</span>
              </li>
            </ul>
            <p :if={@peer_card == []} class="text-sm text-base-content/60">
              No peer card facts yet.
            </p>
          </div>
        </div>

        <div class="rounded border border-base-content/10">
          <div class="border-b border-base-content/10 px-4 py-3">
            <h3 class="flex items-center gap-2 font-semibold">
              <.icon name="hero-command-line" class="size-4 text-base-content/60" /> Representation
            </h3>
          </div>
          <div class="p-4">
            <p :if={present?(@representation)} class="whitespace-pre-wrap text-sm leading-6">
              {@representation}
            </p>
            <p :if={!present?(@representation)} class="text-sm text-base-content/60">
              No representation has been generated yet.
            </p>
          </div>
        </div>
      </div>

      <div class="rounded border border-base-content/10">
        <div class="border-b border-base-content/10 px-4 py-3">
          <h3 class="flex items-center gap-2 font-semibold">
            <.icon name="hero-code-bracket-square" class="size-4 text-base-content/60" />
            Raw Honcho context
          </h3>
        </div>
        <pre class="max-h-[24rem] overflow-auto p-4 text-xs leading-relaxed"><code>{@context_json}</code></pre>
      </div>
    </div>
    """
  end

  defp memory_result(%{result: {:error, :missing_config}} = assigns) do
    ~H"""
    <div class="rounded border border-warning/30 bg-warning/10 p-4 text-sm">
      <p class="font-medium">Honcho is not configured.</p>
      <p class="mt-1 text-base-content/70">
        Set HONCHO_API_KEY, HONCHO_WORKSPACE_ID, and optionally HONCHO_BASE_URL, then restart the server.
      </p>
    </div>
    """
  end

  defp memory_result(%{result: {:error, :missing_honcho_person_id}} = assigns) do
    ~H"""
    <div class="rounded border border-warning/30 bg-warning/10 p-4 text-sm">
      <p class="font-medium">Honcho person ID is missing.</p>
      <p class="mt-1 text-base-content/70">
        Create a Honcho peer for this person, then memory inspection can read from Honcho.
      </p>
      <button type="button" phx-click="create_peer" class="btn btn-primary btn-sm mt-4">
        Create Honcho peer
      </button>
    </div>
    """
  end

  defp memory_result(%{result: {:error, {:http_error, status, body}}} = assigns) do
    assigns =
      assigns
      |> assign(:status, status)
      |> assign(:body_json, encode_json(body))

    ~H"""
    <div class="rounded border border-error/30 bg-error/10 p-4 text-sm">
      <p class="font-medium">Honcho returned HTTP {@status}.</p>
      <pre class="mt-3 max-h-64 overflow-auto text-xs"><code>{@body_json}</code></pre>
    </div>
    """
  end

  defp memory_result(%{result: {:error, {:request_failed, exception}}} = assigns) do
    assigns = assign(assigns, :message, Exception.message(exception))

    ~H"""
    <div class="rounded border border-error/30 bg-error/10 p-4 text-sm">
      <p class="font-medium">Honcho request failed.</p>
      <p class="mt-1 text-base-content/70">{@message}</p>
    </div>
    """
  end

  defp memory_result(assigns) do
    ~H"""
    <div class="rounded border border-base-content/10 p-4 text-sm text-base-content/70">
      Select a person to inspect memory.
    </div>
    """
  end

  attr :result, :any, required: true

  defp relationship_result(%{result: {:ok, inspection}} = assigns) do
    messages = relationship_messages(inspection.context)

    assigns =
      assigns
      |> assign(:session_id, inspection.honcho_session_id)
      |> assign(:user_peer_id, inspection.user.honcho_peer_id)
      |> assign(:message_count, length(messages))
      |> assign(
        :latest_user_message,
        latest_message_for_peer(messages, inspection.user.honcho_peer_id)
      )
      |> assign(
        :latest_person_message,
        latest_message_for_other_peer(messages, inspection.user.honcho_peer_id)
      )
      |> assign(:context_json, encode_json(inspection.context))

    ~H"""
    <div id="relationship-memory-panel" class="mt-4 rounded border border-base-content/10 bg-base-100">
      <div class="flex flex-col gap-2 sm:flex-row sm:items-start sm:justify-between">
        <div class="p-4">
          <h3 class="flex items-center gap-2 text-sm font-semibold">
            <.icon name="hero-link" class="size-4 text-base-content/60" /> Current user relationship
          </h3>
          <dl class="mt-3 grid gap-3 text-xs sm:grid-cols-3">
            <div>
              <dt class="uppercase text-base-content/45">User peer</dt>
              <dd id="relationship-user-peer" class="mt-1 truncate font-mono text-base-content/80">
                {@user_peer_id}
              </dd>
            </div>
            <div>
              <dt class="uppercase text-base-content/45">Session</dt>
              <dd id="relationship-session-id" class="mt-1 truncate font-mono text-base-content/80">
                {@session_id}
              </dd>
            </div>
            <div>
              <dt class="uppercase text-base-content/45">Messages</dt>
              <dd id="relationship-message-count" class="mt-1 font-medium text-base-content/80">
                {@message_count}
              </dd>
            </div>
          </dl>
        </div>
      </div>

      <div class="grid gap-px border-y border-base-content/10 bg-base-content/10 md:grid-cols-2">
        <div class="bg-base-100 p-4">
          <p class="flex items-center gap-2 text-xs font-semibold uppercase text-base-content/50">
            <.icon name="hero-user-circle" class="size-4" /> Latest user turn
          </p>
          <p
            id="relationship-latest-user"
            class="mt-2 min-h-12 text-sm leading-6 text-base-content/80"
          >
            {message_content(@latest_user_message)}
          </p>
        </div>
        <div class="bg-base-100 p-4">
          <p class="flex items-center gap-2 text-xs font-semibold uppercase text-base-content/50">
            <.icon name="hero-sparkles" class="size-4" /> Latest Abi turn
          </p>
          <p
            id="relationship-latest-person"
            class="mt-2 min-h-12 text-sm leading-6 text-base-content/80"
          >
            {message_content(@latest_person_message)}
          </p>
        </div>
      </div>

      <details class="group">
        <summary class="flex cursor-pointer items-center justify-between px-4 py-3 text-sm font-medium text-base-content/75 transition-colors hover:bg-base-200/60">
          <span class="flex items-center gap-2">
            <.icon name="hero-code-bracket-square" class="size-4 text-base-content/50" />
            Raw relationship context
          </span>
          <.icon name="hero-chevron-down" class="size-4 transition-transform group-open:rotate-180" />
        </summary>
        <pre class="max-h-72 overflow-auto border-t border-base-content/10 bg-base-200/60 p-4 text-xs leading-relaxed"><code>{@context_json}</code></pre>
      </details>
    </div>
    """
  end

  defp relationship_result(%{result: {:error, :missing_config}} = assigns) do
    ~H"""
    <div class="mt-4 rounded border border-warning/30 bg-warning/10 p-4 text-sm">
      <p class="font-medium">Relationship memory needs Honcho configuration.</p>
    </div>
    """
  end

  defp relationship_result(%{result: {:error, :missing_honcho_person_id}} = assigns) do
    ~H"""
    <div class="mt-4 rounded border border-warning/30 bg-warning/10 p-4 text-sm">
      <p class="font-medium">Relationship memory needs Abi's Honcho peer first.</p>
    </div>
    """
  end

  defp relationship_result(%{result: {:error, :missing_honcho_user_peer_id}} = assigns) do
    ~H"""
    <div class="mt-4 rounded border border-warning/30 bg-warning/10 p-4 text-sm">
      <p class="font-medium">This user does not have a Honcho peer yet.</p>
      <p class="mt-1 text-base-content/70">
        Start a test-mode voice session to create the user-Abi relationship memory.
      </p>
    </div>
    """
  end

  defp relationship_result(%{result: {:error, {:http_error, status, body}}} = assigns) do
    assigns =
      assigns
      |> assign(:status, status)
      |> assign(:body_json, encode_json(body))

    ~H"""
    <div class="mt-4 rounded border border-error/30 bg-error/10 p-4 text-sm">
      <p class="font-medium">Relationship context returned HTTP {@status}.</p>
      <pre class="mt-3 max-h-48 overflow-auto text-xs"><code>{@body_json}</code></pre>
    </div>
    """
  end

  defp relationship_result(%{result: {:error, {:request_failed, exception}}} = assigns) do
    assigns = assign(assigns, :message, Exception.message(exception))

    ~H"""
    <div class="mt-4 rounded border border-error/30 bg-error/10 p-4 text-sm">
      <p class="font-medium">Relationship context request failed.</p>
      <p class="mt-1 text-base-content/70">{@message}</p>
    </div>
    """
  end

  defp relationship_result(assigns) do
    ~H"""
    <div class="mt-4 rounded border border-base-content/10 p-4 text-sm text-base-content/70">
      Select a person to inspect relationship memory.
    </div>
    """
  end

  defp inspect_memory(nil, _scope), do: :idle

  defp inspect_memory(person, scope) do
    HonchoClient.inspect_person_memory(person, scope)
  end

  defp inspect_relationship(nil, _scope), do: :idle

  defp inspect_relationship(_person, %{user: nil}), do: {:error, :missing_honcho_user_peer_id}

  defp inspect_relationship(person, scope) do
    user = Accounts.get_user!(scope.user.id)

    cond do
      !HonchoClient.configured?() ->
        {:error, :missing_config}

      !present?(person.honcho_person_id) ->
        {:error, :missing_honcho_person_id}

      !present?(user.honcho_peer_id) ->
        {:error, :missing_honcho_user_peer_id}

      true ->
        session_id = Honcho.Memory.relationship_session_id(user, person)

        case HonchoClient.get_session_context(session_id) do
          {:ok, context} ->
            {:ok, %{user: user, honcho_session_id: session_id, context: context}}

          {:error, reason} ->
            {:error, reason}
        end
    end
  end

  defp refresh_memory(socket, person) do
    memory_result = inspect_memory(person, socket.assigns.current_scope)
    relationship_result = inspect_relationship(person, socket.assigns.current_scope)

    socket
    |> assign(:memory_result, memory_result)
    |> assign(:relationship_result, relationship_result)
    |> assign(:peer_card_form, peer_card_form(memory_result))
  end

  defp master_status({:ok, _inspection}), do: "Loaded"
  defp master_status({:error, :missing_config}), do: "Needs config"
  defp master_status({:error, :missing_honcho_person_id}), do: "Needs peer ID"
  defp master_status({:error, _reason}), do: "Error"
  defp master_status(:idle), do: "Not loaded"

  defp relationship_status({:ok, _inspection}), do: "Loaded"
  defp relationship_status({:error, :missing_config}), do: "Needs config"
  defp relationship_status({:error, :missing_honcho_person_id}), do: "Needs Abi peer"
  defp relationship_status({:error, :missing_honcho_user_peer_id}), do: "Needs user peer"
  defp relationship_status({:error, _reason}), do: "Error"
  defp relationship_status(:idle), do: "Not loaded"

  defp relationship_messages(%{"messages" => messages}) when is_list(messages), do: messages
  defp relationship_messages(%{messages: messages}) when is_list(messages), do: messages
  defp relationship_messages(_context), do: []

  defp latest_message_for_peer(messages, peer_id) do
    messages
    |> Enum.reverse()
    |> Enum.find(fn message -> message_peer_id(message) == peer_id end)
  end

  defp latest_message_for_other_peer(messages, peer_id) do
    messages
    |> Enum.reverse()
    |> Enum.find(fn message ->
      message_peer_id = message_peer_id(message)
      present?(message_peer_id) and message_peer_id != peer_id
    end)
  end

  defp message_content(nil), do: "No message recorded yet."

  defp message_content(message) when is_map(message) do
    Map.get(message, "content") || Map.get(message, :content) || "No message content."
  end

  defp message_peer_id(message) when is_map(message) do
    Map.get(message, "peer_id") || Map.get(message, :peer_id)
  end

  defp message_peer_id(_message), do: nil

  defp encode_json(value), do: Jason.encode!(value, pretty: true)

  defp peer_card_form(memory_result) do
    to_form(%{"facts" => peer_card_text(memory_result)}, as: :peer_card)
  end

  defp peer_card_text({:ok, %{master_context: master_context}}) do
    master_context
    |> context_peer_card()
    |> Enum.join("\n")
  end

  defp peer_card_text(_memory_result), do: ""

  defp context_peer_card(master_context) do
    case get_context_value(master_context, "peer_card") do
      facts when is_list(facts) -> Enum.filter(facts, &present?/1)
      _other -> []
    end
  end

  defp context_representation(master_context),
    do: get_context_value(master_context, "representation")

  defp get_context_value(context, "peer_card") when is_map(context) do
    Map.get(context, "peer_card") || Map.get(context, :peer_card)
  end

  defp get_context_value(context, "representation") when is_map(context) do
    Map.get(context, "representation") || Map.get(context, :representation)
  end

  defp get_context_value(_context, _key), do: nil

  defp parse_peer_card_facts(facts_text) do
    facts_text
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  defp default_peer_id(person), do: person.slug

  defp replace_person(people, person) do
    Enum.map(people, fn
      existing_person when existing_person.id == person.id -> person
      existing_person -> existing_person
    end)
  end

  defp create_peer_error(:missing_config), do: "Honcho is not configured."
  defp create_peer_error(:missing_peer_id), do: "This person needs a slug before creating a peer."
  defp create_peer_error({:http_error, status, _body}), do: "Honcho returned HTTP #{status}."
  defp create_peer_error({:request_failed, exception}), do: Exception.message(exception)
  defp create_peer_error(_reason), do: "Could not create the Honcho peer."

  defp save_peer_card_error(:missing_config), do: "Honcho is not configured."
  defp save_peer_card_error(:missing_peer_id), do: "This person needs a Honcho peer ID first."
  defp save_peer_card_error({:http_error, status, _body}), do: "Honcho returned HTTP #{status}."
  defp save_peer_card_error({:request_failed, exception}), do: Exception.message(exception)
  defp save_peer_card_error(_reason), do: "Could not save the peer card."

  defp selected_person(_people, nil), do: nil

  defp selected_person(people, person_id) do
    Enum.find(people, &(to_string(&1.id) == person_id))
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(value), do: not is_nil(value)
end
