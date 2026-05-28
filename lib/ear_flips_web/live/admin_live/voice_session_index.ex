defmodule EarFlipsWeb.AdminLive.VoiceSessionIndex do
  use EarFlipsWeb, :live_view

  alias EarFlips.Voice

  @impl true
  def mount(_params, _session, socket) do
    voice_sessions = Voice.list_voice_sessions(socket.assigns.current_scope)

    {:ok,
     socket
     |> assign(:page_title, "Voice sessions")
     |> assign(:voice_sessions, voice_sessions)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:voice_sessions}>
      <.header>
        Voice sessions
        <:subtitle>
          Speech Engine session history. Start new conversations from a person's detail page.
        </:subtitle>
      </.header>

      <div class="overflow-hidden rounded border border-base-content/10 bg-base-100">
        <table class="w-full table-fixed text-left text-sm">
          <thead class="border-b border-base-content/10 bg-base-200/60 text-xs uppercase text-base-content/60">
            <tr>
              <th class="w-28 px-4 py-3 font-semibold">Status</th>
              <th class="w-28 px-4 py-3 font-semibold">Mode</th>
              <th class="w-1/5 px-4 py-3 font-semibold">Person</th>
              <th class="w-1/5 px-4 py-3 font-semibold">User</th>
              <th class="w-1/5 px-4 py-3 font-semibold">Started</th>
              <th class="w-40 px-4 py-3 font-semibold">Engine</th>
              <th class="w-40 px-4 py-3 font-semibold">Honcho</th>
              <th class="px-4 py-3 font-semibold">Conversation</th>
            </tr>
          </thead>
          <tbody id="voice-sessions-table" class="divide-y divide-base-content/10">
            <tr :if={@voice_sessions == []}>
              <td colspan="8" class="px-4 py-10 text-center text-base-content/60">
                No voice sessions have been recorded yet.
              </td>
            </tr>
            <tr
              :for={voice_session <- @voice_sessions}
              id={"voice-session-#{voice_session.id}"}
              phx-click={JS.navigate(~p"/voice-sessions/#{voice_session.id}")}
              tabindex="0"
              role="link"
              class="cursor-pointer transition-colors hover:bg-base-200/50 focus:bg-base-200/60 focus:outline-none"
            >
              <td class="px-4 py-3">
                <span class="rounded-full bg-base-200 px-2 py-1 text-xs font-medium">
                  {voice_session.status}
                </span>
              </td>
              <td class="px-4 py-3 text-base-content/70">{voice_session.mode}</td>
              <td class="px-4 py-3 font-medium">
                <%= if voice_session.person do %>
                  <.link navigate={~p"/people/#{voice_session.person.id}"} class="hover:underline">
                    {voice_session.person.name}
                  </.link>
                <% else %>
                  Unknown
                <% end %>
              </td>
              <td class="truncate px-4 py-3 text-base-content/70">
                {if voice_session.user, do: voice_session.user.email, else: "Unknown"}
              </td>
              <td class="px-4 py-3 text-base-content/70">
                {EarFlipsWeb.AdminLive.Formatting.datetime(voice_session.started_at)}
              </td>
              <td class="px-4 py-3 font-mono text-xs text-base-content/70">
                {engine_label(voice_session)}
              </td>
              <td class="truncate px-4 py-3 font-mono text-xs text-base-content/70">
                {honcho_session_label(voice_session)}
              </td>
              <td class="truncate px-4 py-3 font-mono text-xs text-base-content/70">
                {EarFlipsWeb.AdminLive.Formatting.compact_id(voice_session.conversation_id)}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </Layouts.app>
    """
  end

  defp engine_label(%{metadata: %{"openai" => openai}}) when is_map(openai) do
    model = Map.get(openai, "model", "default")
    reasoning_effort = Map.get(openai, "reasoning_effort", "default")
    "#{model} · #{reasoning_effort}"
  end

  defp engine_label(_voice_session), do: "default"

  defp honcho_session_label(%{honcho_session_id: honcho_session_id})
       when is_binary(honcho_session_id) and honcho_session_id != "" do
    EarFlipsWeb.AdminLive.Formatting.compact_id(honcho_session_id)
  end

  defp honcho_session_label(_voice_session), do: "not linked"
end
