defmodule EarFlipsWeb.AdminLive.VoiceSessionTest do
  use EarFlipsWeb, :live_view

  alias EarFlips.Catalog
  alias EarFlips.OpenAI
  alias EarFlips.Speech.EngineOptions

  @minimum_default_max_tokens 320

  @impl true
  def mount(_params, _session, socket) do
    people = Catalog.list_people(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, "Voice test")
     |> assign(:people, people)
     |> assign(:openai_model, openai_model())
     |> assign(:openai_reasoning_effort, openai_reasoning_effort())
     |> assign(:openai_models, EngineOptions.models())
     |> assign(:openai_reasoning_efforts, EngineOptions.reasoning_efforts())
     |> assign(:openai_max_tokens, openai_max_tokens())
     |> assign(:selected_mode, "test")
     |> assign(:selected_person, List.first(people))}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    selected_person = selected_person(socket.assigns.people, params["person_id"])

    can_author_person =
      selected_person && Catalog.can_author_person?(socket.assigns.current_scope, selected_person)

    selected_mode = selected_mode(params["mode"], can_author_person)

    {:noreply,
     socket
     |> assign(:selected_person, selected_person)
     |> assign(:can_author_person, can_author_person)
     |> assign(:selected_mode, selected_mode)}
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
          <%= if @selected_person do %>
            <li class="text-base-content/35">/</li>
            <li>
              <.link
                navigate={~p"/people/#{@selected_person.id}"}
                class="rounded px-1.5 py-1 font-medium transition-colors hover:bg-base-200 hover:text-base-content"
              >
                {@selected_person.name}
              </.link>
            </li>
            <li class="text-base-content/35">/</li>
            <li class="font-medium text-base-content/80" aria-current="page">
              {mode_title(@selected_mode)}
            </li>
          <% else %>
            <li class="text-base-content/35">/</li>
            <li class="font-medium text-base-content/80" aria-current="page">Voice</li>
          <% end %>
        </ol>
      </nav>

      <.header>
        {mode_title(@selected_mode)}
        <:subtitle>{mode_subtitle(@selected_mode, @selected_person)}</:subtitle>
        <:actions>
          <.link
            navigate={~p"/voice-sessions"}
            class="rounded border border-base-content/15 px-3 py-2 text-sm font-medium transition-colors hover:bg-base-200"
          >
            Sessions
          </.link>
        </:actions>
      </.header>

      <div class="grid gap-6 lg:grid-cols-[20rem_1fr]">
        <aside class="rounded border border-base-content/10 bg-base-100 p-4">
          <h2 class="flex items-center gap-2 text-sm font-semibold uppercase text-base-content/60">
            <.icon name="hero-user-group" class="size-4" /> People
          </h2>
          <p class="mt-2 text-sm text-base-content/60">
            Switch personality while keeping the current voice mode.
          </p>

          <div class="mt-3 space-y-1">
            <.link
              :for={person <- @people}
              navigate={~p"/voice-sessions/test?person_id=#{person.id}&mode=#{@selected_mode}"}
              class={[
                "flex items-center gap-2 rounded px-3 py-2 text-sm transition-colors hover:bg-base-200",
                @selected_person && @selected_person.id == person.id && "bg-base-200 font-medium"
              ]}
            >
              <.icon name="hero-microphone" class="size-4 text-base-content/50" />
              <span>{person.name}</span>
            </.link>
          </div>
        </aside>

        <section class="rounded border border-base-content/10 bg-base-100 p-6">
          <%= if @selected_person do %>
            <div class="flex flex-col gap-2 sm:flex-row sm:items-start sm:justify-between">
              <div>
                <p class="text-xs font-semibold uppercase tracking-wide text-base-content/50">
                  {(@selected_mode == "author" && "Authoring conversation") ||
                    "User test conversation"}
                </p>
                <h2 class="mt-1 text-2xl font-semibold">{@selected_person.name}</h2>
                <p class="mt-1 text-sm text-base-content/60">
                  {@selected_person.slug} · {@selected_person.role}
                </p>
              </div>
              <div class="flex flex-wrap gap-2">
                <.link
                  :if={@can_author_person}
                  id="voice-mode-author"
                  patch={~p"/voice-sessions/test?person_id=#{@selected_person.id}&mode=author"}
                  class={[
                    "rounded-full px-3 py-1 text-xs font-medium transition-colors",
                    @selected_mode == "author" && "bg-base-content text-base-100",
                    @selected_mode != "author" && "bg-base-200 text-base-content/70 hover:bg-base-300"
                  ]}
                >
                  Train {@selected_person.name}
                </.link>
                <.link
                  id="voice-mode-test"
                  patch={~p"/voice-sessions/test?person_id=#{@selected_person.id}&mode=test"}
                  class={[
                    "rounded-full px-3 py-1 text-xs font-medium transition-colors",
                    @selected_mode == "test" && "bg-base-content text-base-100",
                    @selected_mode != "test" && "bg-base-200 text-base-content/70 hover:bg-base-300"
                  ]}
                >
                  Talk as a user
                </.link>
              </div>
            </div>
            <p class="mt-3 text-sm text-base-content/65">
              <%= if @selected_mode == "author" do %>
                Authoring mode: talk about how {@selected_person.name} should behave. This does not save memory yet.
              <% else %>
                User test mode: talk to {@selected_person.name} as an end user and hear how the personality responds.
              <% end %>
            </p>

            <div
              id="voice-test-session"
              phx-hook="VoiceTestSession"
              phx-update="ignore"
              data-person-id={@selected_person.id}
              data-mode={@selected_mode}
              data-token-url={~p"/elevenlabs/speech-engine/token"}
              class="mt-6 rounded border border-base-content/10 bg-base-200/35 p-4"
            >
              <div class="mb-4 grid gap-3 rounded border border-base-content/10 bg-base-100 p-3 md:grid-cols-[1fr_1fr_8rem]">
                <label class="text-xs font-semibold text-base-content/50">
                  <span class="uppercase tracking-wide">Model</span>
                  <select
                    id="voice-openai-model-select"
                    data-role="openai-model"
                    class="mt-1 block h-11 w-full rounded border border-base-content/15 bg-base-100 px-3 text-sm font-medium leading-none text-base-content"
                  >
                    <%= for {model, label} <- @openai_models do %>
                      <option value={model} selected={model == @openai_model}>{label}</option>
                    <% end %>
                  </select>
                </label>
                <label class="text-xs font-semibold text-base-content/50">
                  <span class="uppercase tracking-wide">Thinking</span>
                  <select
                    id="voice-openai-reasoning-select"
                    data-role="openai-reasoning-effort"
                    class="mt-1 block h-11 w-full rounded border border-base-content/15 bg-base-100 px-3 text-sm font-medium leading-none text-base-content"
                  >
                    <%= for {effort, label} <- @openai_reasoning_efforts do %>
                      <option value={effort} selected={effort == @openai_reasoning_effort}>
                        {label}
                      </option>
                    <% end %>
                  </select>
                </label>
                <label class="text-xs font-semibold text-base-content/50">
                  <span class="uppercase tracking-wide">Tokens</span>
                  <input
                    id="voice-openai-max-tokens"
                    data-role="openai-max-tokens"
                    type="number"
                    min="40"
                    max="1000"
                    step="10"
                    value={@openai_max_tokens}
                    class="mt-1 block h-11 w-full rounded border border-base-content/15 bg-base-100 px-3 text-sm font-medium leading-none text-base-content"
                  />
                </label>
              </div>

              <div class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <p class="text-sm font-medium">Conversation status</p>
                  <p data-role="status" class="mt-1 text-sm text-base-content/60">Idle</p>
                </div>
                <div class="flex gap-2">
                  <button
                    id="voice-test-start"
                    type="button"
                    data-role="start"
                    class="rounded bg-base-content px-3 py-2 text-sm font-medium text-base-100 transition-opacity hover:opacity-90 disabled:cursor-not-allowed disabled:opacity-40"
                  >
                    Start
                  </button>
                  <button
                    id="voice-test-end"
                    type="button"
                    data-role="end"
                    disabled
                    class="rounded border border-base-content/15 px-3 py-2 text-sm font-medium transition-colors hover:bg-base-100 disabled:cursor-not-allowed disabled:opacity-40"
                  >
                    End
                  </button>
                </div>
              </div>

              <div class="mt-4 rounded bg-base-100 p-3">
                <p class="text-xs font-semibold uppercase tracking-wide text-base-content/50">
                  Events
                </p>
                <ol data-role="events" class="mt-2 space-y-2 text-sm text-base-content/75">
                  <li class="text-base-content/50">No events yet.</li>
                </ol>
              </div>
            </div>
          <% else %>
            <div class="rounded border border-dashed border-base-content/20 p-10 text-center text-base-content/60">
              Create a person before starting a voice test.
            </div>
          <% end %>
        </section>
      </div>
    </Layouts.app>
    """
  end

  defp selected_person(people, nil), do: List.first(people)

  defp selected_person(people, person_id) do
    Enum.find(people, &(&1.id == person_id)) || List.first(people)
  end

  defp selected_mode("author", true), do: "author"
  defp selected_mode("test", _can_author_person), do: "test"
  defp selected_mode(_mode, _can_author_person), do: "test"

  defp mode_title("author"), do: "Train personality"
  defp mode_title("test"), do: "Talk as a user"
  defp mode_title(_mode), do: "Voice"

  defp mode_subtitle("author", person) when not is_nil(person) do
    "Authoring mode for #{person.name}. Shape behavior without saving memory automatically."
  end

  defp mode_subtitle("test", person) when not is_nil(person) do
    "User test mode for #{person.name}. Hear how the personality responds."
  end

  defp mode_subtitle(_mode, _person), do: "Start a live ElevenLabs Speech Engine session."

  defp openai_model do
    OpenAI.Client.config()
    |> Map.get(:model)
    |> case do
      model when is_binary(model) and model != "" -> model
      _other -> "OpenAI model not configured"
    end
  end

  defp openai_reasoning_effort do
    OpenAI.Client.config()
    |> Map.get(:reasoning_effort)
    |> case do
      effort when is_binary(effort) and effort != "" -> effort
      effort when is_atom(effort) -> Atom.to_string(effort)
      _other -> "minimal"
    end
  end

  defp openai_max_tokens do
    OpenAI.Client.config()
    |> Map.get(:max_tokens)
    |> case do
      max_tokens when is_integer(max_tokens) ->
        max_tokens_or_floor(max_tokens)

      max_tokens when is_binary(max_tokens) and max_tokens != "" ->
        max_tokens_or_floor(max_tokens)

      _other ->
        @minimum_default_max_tokens
    end
  end

  defp max_tokens_or_floor(max_tokens) when is_binary(max_tokens) do
    case Integer.parse(String.trim(max_tokens)) do
      {max_tokens, ""} -> max_tokens_or_floor(max_tokens)
      _other -> @minimum_default_max_tokens
    end
  end

  defp max_tokens_or_floor(max_tokens), do: Kernel.max(max_tokens, @minimum_default_max_tokens)
end
