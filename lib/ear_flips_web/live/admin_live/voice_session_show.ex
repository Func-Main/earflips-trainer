defmodule EarFlipsWeb.AdminLive.VoiceSessionShow do
  use EarFlipsWeb, :live_view

  alias EarFlips.Voice

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    voice_session = Voice.get_voice_session!(socket.assigns.current_scope, id)

    {:ok,
     socket
     |> assign(:page_title, "Voice session")
     |> assign(:voice_session, voice_session)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:voice_sessions}>
      <nav aria-label="Breadcrumb" class="mb-3 text-sm text-base-content/60">
        <ol class="flex flex-wrap items-center gap-1.5">
          <li>
            <.link
              navigate={~p"/voice-sessions"}
              class="rounded px-1.5 py-1 font-medium transition-colors hover:bg-base-200 hover:text-base-content"
            >
              Voice sessions
            </.link>
          </li>
          <li class="text-base-content/35">/</li>
          <li class="font-medium text-base-content/80" aria-current="page">
            {EarFlipsWeb.AdminLive.Formatting.compact_id(@voice_session.id)}
          </li>
        </ol>
      </nav>

      <.header>
        Voice session
        <:subtitle>
          Inspect transcript, model settings, cached memory, and Honcho linkage for one run.
        </:subtitle>
        <:actions>
          <.link navigate={~p"/voice-sessions"} class="btn btn-sm gap-2">
            <.icon name="hero-arrow-left" class="size-4" /> Sessions
          </.link>
        </:actions>
      </.header>

      <section class="rounded border border-base-content/10 bg-base-100">
        <div class="grid gap-px bg-base-content/10 md:grid-cols-4">
          <.stat label="Status" value={@voice_session.status} icon="hero-signal" />
          <.stat label="Mode" value={@voice_session.mode} icon="hero-pencil-square" />
          <.stat
            label="Started"
            value={EarFlipsWeb.AdminLive.Formatting.datetime(@voice_session.started_at)}
            icon="hero-clock"
          />
          <.stat
            label="Ended"
            value={EarFlipsWeb.AdminLive.Formatting.datetime(@voice_session.ended_at)}
            icon="hero-flag"
          />
        </div>

        <div class="grid gap-px border-t border-base-content/10 bg-base-content/10 lg:grid-cols-2">
          <div class="bg-base-100 p-4">
            <h2 class="flex items-center gap-2 text-sm font-semibold">
              <.icon name="hero-user-circle" class="size-4 text-base-content/60" /> Participants
            </h2>
            <dl class="mt-3 grid gap-3 text-sm">
              <div>
                <dt class="text-xs uppercase text-base-content/45">Person</dt>
                <dd class="mt-1 font-medium">
                  <%= if @voice_session.person do %>
                    <.link navigate={~p"/people/#{@voice_session.person.id}"} class="hover:underline">
                      {@voice_session.person.name}
                    </.link>
                  <% else %>
                    Unknown
                  <% end %>
                </dd>
              </div>
              <div>
                <dt class="text-xs uppercase text-base-content/45">User</dt>
                <dd class="mt-1 truncate">
                  {if @voice_session.user, do: @voice_session.user.email, else: "Unknown"}
                </dd>
              </div>
            </dl>
          </div>

          <div class="bg-base-100 p-4">
            <h2 class="flex items-center gap-2 text-sm font-semibold">
              <.icon name="hero-link" class="size-4 text-base-content/60" /> External IDs
            </h2>
            <dl class="mt-3 grid gap-3 text-sm">
              <div>
                <dt class="text-xs uppercase text-base-content/45">Honcho session</dt>
                <dd id="voice-session-honcho-id" class="mt-1 truncate font-mono text-xs">
                  {id_label(@voice_session.honcho_session_id, "not linked")}
                </dd>
              </div>
              <div>
                <dt class="text-xs uppercase text-base-content/45">ElevenLabs conversation</dt>
                <dd id="voice-session-conversation-id" class="mt-1 truncate font-mono text-xs">
                  {id_label(@voice_session.conversation_id, "not bound")}
                </dd>
              </div>
            </dl>
          </div>
        </div>
      </section>

      <div class="mt-6 grid gap-6 xl:grid-cols-[1.2fr_0.8fr]">
        <section class="rounded border border-base-content/10 bg-base-100">
          <div class="border-b border-base-content/10 px-4 py-3">
            <h2 class="flex items-center gap-2 font-semibold">
              <.icon name="hero-chat-bubble-left-right" class="size-4 text-base-content/60" />
              Transcript
            </h2>
          </div>
          <div id="voice-session-transcript" class="divide-y divide-base-content/10">
            <div
              :if={transcript_events(@voice_session) == []}
              class="p-6 text-sm text-base-content/60"
            >
              No transcript events recorded.
            </div>
            <div
              :for={event <- transcript_events(@voice_session)}
              id={"transcript-event-#{event_index(event)}"}
              class="p-4"
            >
              <p class="flex items-center gap-2 text-xs font-semibold uppercase text-base-content/50">
                <.icon name={event_icon(event)} class="size-4" />
                {event_label(event)}
              </p>
              <p class="mt-2 whitespace-pre-wrap text-sm leading-6 text-base-content/85">
                {event_content(event)}
              </p>
            </div>
          </div>
        </section>

        <div class="space-y-6">
          <section class="rounded border border-base-content/10 bg-base-100">
            <div class="border-b border-base-content/10 px-4 py-3">
              <h2 class="flex items-center gap-2 font-semibold">
                <.icon name="hero-cpu-chip" class="size-4 text-base-content/60" /> Engine
              </h2>
            </div>
            <dl id="voice-session-engine" class="grid gap-3 p-4 text-sm">
              <.metadata_row
                label="Voice"
                value={elevenlabs_value(@voice_session, "voice_id", "default")}
              />
              <.metadata_row label="Model" value={openai_value(@voice_session, "model", "default")} />
              <.metadata_row
                label="Thinking"
                value={openai_value(@voice_session, "reasoning_effort", "default")}
              />
              <.metadata_row
                label="Max tokens"
                value={openai_value(@voice_session, "max_tokens", "default")}
              />
            </dl>
          </section>

          <section class="rounded border border-base-content/10 bg-base-100">
            <div class="border-b border-base-content/10 px-4 py-3">
              <h2 class="flex items-center gap-2 font-semibold">
                <.icon name="hero-circle-stack" class="size-4 text-base-content/60" /> Cached memory
              </h2>
            </div>
            <div id="voice-session-memory" class="p-4">
              <%= if cached_memory(@voice_session) do %>
                <dl class="grid gap-3 text-sm">
                  <.metadata_row
                    label="Master keys"
                    value={map_size_label(master_memory(@voice_session))}
                  />
                  <.metadata_row
                    label="Relationship keys"
                    value={map_size_label(relationship_memory(@voice_session))}
                  />
                </dl>
                <details class="mt-4 rounded border border-base-content/10">
                  <summary class="cursor-pointer px-3 py-2 text-sm font-medium hover:bg-base-200/60">
                    Raw cached memory
                  </summary>
                  <pre class="max-h-72 overflow-auto border-t border-base-content/10 bg-base-200/60 p-3 text-xs leading-relaxed"><code>{encode_json(cached_memory(@voice_session))}</code></pre>
                </details>
              <% else %>
                <p class="text-sm text-base-content/60">No cached memory snapshot recorded.</p>
              <% end %>
            </div>
          </section>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :label, :string, required: true
  attr :value, :string, required: true
  attr :icon, :string, required: true

  defp stat(assigns) do
    ~H"""
    <div class="bg-base-100 p-4">
      <dt class="flex items-center gap-2 text-xs font-semibold uppercase text-base-content/45">
        <.icon name={@icon} class="size-4" /> {@label}
      </dt>
      <dd class="mt-2 truncate text-sm font-medium">{@value}</dd>
    </div>
    """
  end

  attr :label, :string, required: true
  attr :value, :any, required: true

  defp metadata_row(assigns) do
    ~H"""
    <div>
      <dt class="text-xs uppercase text-base-content/45">{@label}</dt>
      <dd class="mt-1 break-words font-mono text-xs text-base-content/80">{to_string(@value)}</dd>
    </div>
    """
  end

  defp transcript_events(%{transcript: %{"events" => events}}) when is_list(events) do
    events
    |> Enum.with_index()
    |> Enum.map(fn {event, index} -> Map.put(event, "__index", index) end)
  end

  defp transcript_events(_voice_session), do: []

  defp event_index(%{"__index" => index}), do: index

  defp event_label(%{"type" => "user_transcript"}), do: "User transcript"
  defp event_label(%{"type" => "agent_response"}), do: "Abi response"
  defp event_label(%{"role" => role}) when is_binary(role), do: role
  defp event_label(%{"source" => source}) when is_binary(source), do: source
  defp event_label(%{"type" => type}) when is_binary(type), do: type
  defp event_label(_event), do: "Event"

  defp event_icon(%{"type" => "user_transcript"}), do: "hero-user-circle"
  defp event_icon(%{"type" => "agent_response"}), do: "hero-sparkles"
  defp event_icon(_event), do: "hero-document-text"

  defp event_content(%{"user_transcript" => transcript}) when is_list(transcript) do
    transcript
    |> Enum.map(&event_content/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.join("\n")
  end

  defp event_content(%{"content" => content}) when is_binary(content), do: content
  defp event_content(%{"message" => message}) when is_binary(message), do: message
  defp event_content(%{"payload" => payload}) when is_binary(payload), do: payload
  defp event_content(event) when is_map(event), do: encode_json(Map.delete(event, "__index"))
  defp event_content(_event), do: ""

  defp openai_value(%{metadata: %{"openai" => openai}}, key, default) when is_map(openai) do
    Map.get(openai, key, default)
  end

  defp openai_value(_voice_session, _key, default), do: default

  defp elevenlabs_value(%{metadata: %{"elevenlabs" => elevenlabs}}, key, default)
       when is_map(elevenlabs) do
    Map.get(elevenlabs, key, default)
  end

  defp elevenlabs_value(_voice_session, _key, default), do: default

  defp cached_memory(%{metadata: %{"honcho" => %{"memory" => memory}}}) when is_map(memory),
    do: memory

  defp cached_memory(_voice_session), do: nil

  defp master_memory(voice_session), do: cached_memory(voice_session) |> map_get("master_context")

  defp relationship_memory(voice_session),
    do: cached_memory(voice_session) |> map_get("relationship_context")

  defp map_get(nil, _key), do: nil
  defp map_get(map, key) when is_map(map), do: Map.get(map, key)

  defp map_size_label(value) when is_map(value), do: "#{map_size(value)} keys"
  defp map_size_label(_value), do: "No data"

  defp id_label(value, _fallback) when is_binary(value) and value != "", do: value
  defp id_label(_value, fallback), do: fallback

  defp encode_json(value), do: Jason.encode!(value, pretty: true)
end
