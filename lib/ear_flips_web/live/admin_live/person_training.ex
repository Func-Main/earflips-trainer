defmodule EarFlipsWeb.AdminLive.PersonTraining do
  use EarFlipsWeb, :live_view

  alias EarFlips.Catalog
  alias EarFlips.Honcho.Client
  alias EarFlips.Training

  @pack_slug "master_pack"
  @default_queue_mode "unanswered"
  @queue_modes ~w(unanswered needs_retry all)

  @impl true
  def mount(%{"slug" => slug}, _session, socket) do
    person = Catalog.get_person_by_slug!(socket.assigns.current_scope, slug)

    if Catalog.can_author_person?(socket.assigns.current_scope, person) do
      {:ok,
       socket
       |> assign(:page_title, "Train #{person.name}")
       |> assign(:person, person)
       |> assign(:collections, Training.list_pack_summaries())
       |> assign(:pack, nil)
       |> assign(:card_index, 0)
       |> assign(:default_queue_mode, @default_queue_mode)
       |> assign(:queue_modes, @queue_modes)
       |> assign(:selected_category, nil)
       |> assign(:category_form, category_form(nil))
       |> assign(:queue_mode, @default_queue_mode)
       |> assign(:queue_form, queue_form(@default_queue_mode))
       |> assign(:selected_card_id, nil)
       |> assign(:queue_cards, [])
       |> assign(:queue_total, 0)
       |> assign(:filtered_cards, [])
       |> assign(:filtered_count, 0)
       |> assign(:category_options, [])
       |> assign(:loading_training, true)
       |> assign(:training_load_failed, false)
       |> assign(:pending_training_request, nil)
       |> assign(:training_complete, true)
       |> assign(:form_revision, 0)
       |> assign(:voice_state, "ready")
       |> assign(:transcript, "")
       |> assign(:training_history, %{})
       |> assign(:session_result, %{status: :pending, reason: :not_loaded})
       |> assign(:pending_guided_session_request, nil)
       |> assign(:last_result, :idle)
       |> assign(:answer_form, answer_form(""))
       |> stream(:history_cards, [])}
    else
      {:ok,
       socket
       |> put_flash(:error, "You need author access to train this person.")
       |> push_navigate(to: ~p"/people/#{person.id}")}
    end
  end

  @impl true
  def handle_params(params, _uri, socket) do
    collection_slug = collection_slug(params, socket.assigns.collections)
    queue_mode = selected_queue_mode(params["queue"])
    request = {collection_slug, params["category"], queue_mode, params["card"]}
    current_scope = socket.assigns.current_scope
    person = socket.assigns.person

    {:noreply,
     socket
     |> assign(:pending_training_request, request)
     |> assign(:loading_training, true)
     |> assign(:training_load_failed, false)
     |> assign(:selected_category, params["category"])
     |> assign(:category_form, category_form(params["category"]))
     |> assign(:queue_mode, queue_mode)
     |> assign(:queue_form, queue_form(queue_mode))
     |> assign(:selected_card_id, params["card"])
     |> assign(:queue_cards, [])
     |> assign(:queue_total, 0)
     |> assign(:filtered_cards, [])
     |> assign(:filtered_count, 0)
     |> assign(:training_complete, true)
     |> assign(:answer_form, answer_form(""))
     |> assign(:transcript, "")
     |> assign(:last_result, :idle)
     |> assign(:session_result, %{status: :pending, reason: :not_loaded})
     |> assign(:pending_guided_session_request, nil)
     |> stream(:history_cards, [], reset: true)
     |> start_async({:load_training, request}, fn ->
       load_training_state(current_scope, person, request)
     end)}
  end

  @impl true
  def handle_async({:load_training, request}, {:ok, state}, socket) do
    if socket.assigns.pending_training_request == request do
      card_index =
        selected_card_index(state.queue_cards, state.selected_card_id) ||
          clamped_card_index(socket.assigns.card_index, state.queue_cards)

      selected_card_id = selected_card_id_at(state.queue_cards, card_index)

      current_scope = socket.assigns.current_scope
      person = socket.assigns.person
      pack = state.pack

      {:noreply,
       socket
       |> assign(:pack, state.pack)
       |> assign(:selected_category, state.selected_category)
       |> assign(:category_form, category_form(state.selected_category))
       |> assign(:queue_mode, state.queue_mode)
       |> assign(:queue_form, queue_form(state.queue_mode))
       |> assign(:selected_card_id, selected_card_id)
       |> assign(:filtered_cards, state.filtered_cards)
       |> assign(:filtered_count, length(state.filtered_cards))
       |> assign(:queue_cards, state.queue_cards)
       |> assign(:queue_total, length(state.queue_cards))
       |> assign(:category_options, state.category_options)
       |> assign(:training_history, state.training_history)
       |> assign(:session_result, state.session_result)
       |> assign(:card_index, card_index)
       |> assign(:training_complete, state.queue_cards == [])
       |> assign(:loading_training, false)
       |> assign(:training_load_failed, false)
       |> assign(:pending_guided_session_request, request)
       |> stream(:history_cards, history_cards(state.filtered_cards, state.training_history),
         reset: true
       )
       |> start_async({:prepare_guided_session, request}, fn ->
         Training.prepare_guided_session(current_scope, person, pack)
       end)}
    else
      {:noreply, socket}
    end
  end

  def handle_async({:load_training, request}, {:exit, _reason}, socket) do
    if socket.assigns.pending_training_request == request do
      {:noreply,
       socket
       |> assign(:loading_training, false)
       |> assign(:training_load_failed, true)
       |> put_flash(:error, "Could not load training content.")}
    else
      {:noreply, socket}
    end
  end

  def handle_async({:prepare_guided_session, request}, {:ok, {:ok, session}}, socket) do
    if socket.assigns.pending_guided_session_request == request do
      {:noreply,
       socket
       |> assign(:session_result, session)
       |> assign(:person, Map.get(session, :person, socket.assigns.person))}
    else
      {:noreply, socket}
    end
  end

  def handle_async({:prepare_guided_session, request}, {:ok, {:error, reason}}, socket) do
    if socket.assigns.pending_guided_session_request == request do
      {:noreply,
       assign(socket, :session_result, %{
         status: :pending,
         reason: reason,
         honcho_session_id: socket.assigns.session_result[:honcho_session_id]
       })}
    else
      {:noreply, socket}
    end
  end

  def handle_async({:prepare_guided_session, request}, {:exit, reason}, socket) do
    if socket.assigns.pending_guided_session_request == request do
      {:noreply,
       assign(socket, :session_result, %{
         status: :pending,
         reason: reason,
         honcho_session_id: socket.assigns.session_result[:honcho_session_id]
       })}
    else
      {:noreply, socket}
    end
  end

  def handle_async({:sync_guided_answer, answer_id}, {:ok, {:ok, result}}, socket) do
    {:noreply,
     socket
     |> assign(:last_result, result)
     |> refresh_queue_after_sync()
     |> push_voice_log(sync_log_message(answer_id, result))}
  end

  def handle_async({:sync_guided_answer, answer_id}, {:ok, {:error, reason}}, socket) do
    {:noreply,
     socket
     |> refresh_queue_after_sync()
     |> push_voice_log("Honcho sync could not run for answer #{answer_id}: #{inspect(reason)}")}
  end

  def handle_async({:sync_guided_answer, answer_id}, {:exit, reason}, socket) do
    {:noreply,
     socket
     |> refresh_queue_after_sync()
     |> push_voice_log("Honcho sync crashed for answer #{answer_id}: #{inspect(reason)}")}
  end

  @impl true
  def handle_event("accept", %{"answer" => %{"transcript" => transcript}}, socket) do
    accept_transcript(socket, transcript)
  end

  def handle_event("change_answer", %{"answer" => %{"transcript" => transcript}}, socket)
      when is_binary(transcript) do
    {:noreply,
     socket
     |> assign(:transcript, transcript)
     |> assign(:answer_form, answer_form(transcript))}
  end

  def handle_event("redo", _params, socket) do
    {:noreply,
     socket
     |> reset_answer()
     |> assign(:transcript, "")
     |> assign(:voice_state, "ready")
     |> push_voice_log("UI: redo current card")
     |> maybe_push_read_card()
     |> put_flash(:info, "Transcript cleared. Try this card again.")}
  end

  def handle_event("skip", _params, socket) do
    card = current_card(socket.assigns)

    case Training.skip_guided_card(
           socket.assigns.current_scope,
           socket.assigns.person,
           socket.assigns.pack.slug,
           card.id,
           honcho_session_id: socket.assigns.session_result[:honcho_session_id]
         ) do
      {:ok, result} ->
        {:noreply,
         socket
         |> assign(:last_result, result)
         |> reload_queue_after_answer()
         |> reset_answer()
         |> assign(:transcript, "")
         |> push_voice_log("UI: skipped card")
         |> maybe_push_read_card()}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not record skip: #{inspect(reason)}")}
    end
  end

  def handle_event("retry_answer", %{"id" => answer_id}, socket) do
    case Training.retry_guided_answer(
           socket.assigns.current_scope,
           socket.assigns.person,
           answer_id
         ) do
      {:ok, result} ->
        {:noreply,
         socket
         |> put_flash(:info, retry_flash(result))
         |> assign(:last_result, result)
         |> reload_queue_after_answer()}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not retry training sync: #{inspect(reason)}")}
    end
  end

  def handle_event("select_card", %{"id" => card_id}, socket) do
    {:noreply,
     socket
     |> select_card(card_id, "all")
     |> maybe_push_read_card_if_voice_active()}
  end

  def handle_event(
        "change_category",
        %{"training_category" => %{"category" => category}} = _params,
        socket
      ) do
    category = if category == "", do: nil, else: category

    {:noreply,
     push_patch(
       socket,
       to:
         training_path(
           socket.assigns.person,
           socket.assigns.pack.slug,
           category,
           socket.assigns.queue_mode,
           nil
         )
     )}
  end

  def handle_event("change_queue_mode", %{"training_queue" => %{"queue" => queue_mode}}, socket) do
    queue_mode = selected_queue_mode(queue_mode)

    {:noreply,
     push_patch(
       socket,
       to:
         training_path(
           socket.assigns.person,
           socket.assigns.pack.slug,
           socket.assigns.selected_category,
           queue_mode,
           nil
         )
     )}
  end

  def handle_event("voice_transcript", %{"transcript" => transcript}, socket)
      when is_binary(transcript) do
    classification = Training.classify_voice_turn(transcript, current_card(socket.assigns))

    case classification do
      %{intent: :control, command: command} ->
        handle_voice_control(command, socket)

      %{intent: :noise} ->
        {:noreply, assign(socket, :last_result, classification)}

      %{intent: intent} when intent in [:answer_complete, :answer_incomplete] ->
        transcript = append_transcript(socket.assigns.transcript, classification.transcript)
        classification = Map.put(classification, :transcript, transcript)

        {:noreply,
         socket
         |> assign(:transcript, transcript)
         |> assign(:last_result, classification)
         |> assign(:answer_form, answer_form(transcript))
         |> update(:form_revision, &(&1 + 1))}
    end
  end

  def handle_event("voice_state", %{"state" => state}, socket) when is_binary(state) do
    {:noreply, assign(socket, :voice_state, state)}
  end

  def handle_event("voice_control", %{"command" => "accept"}, socket) do
    accept_transcript(socket, socket.assigns.transcript)
  end

  def handle_event("voice_control", %{"command" => command}, socket) do
    handle_voice_control(command, socket)
  end

  def handle_event("voice_control", _params, socket) do
    {:noreply, socket}
  end

  defp accept_transcript(socket, transcript) do
    card = current_card(socket.assigns)

    case Training.record_guided_answer(
           socket.assigns.current_scope,
           socket.assigns.person,
           socket.assigns.pack.slug,
           card.id,
           transcript,
           honcho_session_id: socket.assigns.session_result[:honcho_session_id]
         ) do
      {:ok, result} ->
        answer_id = result.answer.id
        current_scope = socket.assigns.current_scope
        person = socket.assigns.person
        honcho_configured? = Client.configured?()

        socket =
          socket
          |> put_flash(:info, accepted_local_flash(honcho_configured?))
          |> assign(:last_result, result)
          |> reload_queue_after_answer()
          |> assign(:transcript, "")
          |> reset_answer()
          |> push_voice_log(accepted_local_log(result, honcho_configured?))
          |> maybe_push_read_card()

        {:noreply,
         maybe_start_honcho_sync(socket, current_scope, person, answer_id, honcho_configured?)}

      {:error, :blank_transcript} ->
        {:noreply, put_flash(socket, :error, "Add a transcript before accepting this card.")}

      {:error, reason} ->
        {:noreply,
         put_flash(socket, :error, "Could not save training answer: #{inspect(reason)}")}
    end
  end

  defp handle_voice_control(:accept, socket),
    do: accept_transcript(socket, socket.assigns.transcript)

  defp handle_voice_control("accept", socket),
    do: accept_transcript(socket, socket.assigns.transcript)

  defp handle_voice_control(command, socket) when command in [:redo, "redo"] do
    {:noreply,
     socket
     |> reset_answer()
     |> assign(:transcript, "")
     |> assign(:voice_state, "ready")
     |> push_voice_log("Voice command: redo")
     |> maybe_push_read_card()
     |> put_flash(:info, "Transcript cleared. Try this card again.")}
  end

  defp handle_voice_control(command, socket) when command in [:skip, "skip"] do
    handle_event("skip", %{}, socket)
  end

  defp handle_voice_control(_command, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :card, current_card(assigns))

    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active_section={:people}>
      <nav aria-label="Breadcrumb" class="mb-3 text-sm text-base-content/60">
        <ol class="flex flex-wrap items-center gap-1.5">
          <li>
            <.link navigate={~p"/people"} class="rounded px-1.5 py-1 font-medium hover:bg-base-200">
              People
            </.link>
          </li>
          <li class="text-base-content/35">/</li>
          <li>
            <.link
              navigate={~p"/people/#{@person.id}"}
              class="rounded px-1.5 py-1 font-medium hover:bg-base-200"
            >
              {@person.name}
            </.link>
          </li>
          <li class="text-base-content/35">/</li>
          <li class="font-medium text-base-content/80" aria-current="page">Training</li>
        </ol>
      </nav>

      <section
        id="training-queue-controls"
        class="mb-5 rounded border border-base-content/10 bg-base-100/80 p-4 shadow-sm"
      >
        <div
          :if={@loading_training}
          id="training-content-loading"
          class="text-sm text-base-content/60"
        >
          Loading training content...
        </div>

        <div :if={@training_load_failed} id="training-content-error" class="text-sm text-error">
          Training content could not be loaded.
        </div>

        <div :if={@pack && !@loading_training} class="space-y-4">
          <div>
            <p class="text-xs font-semibold uppercase tracking-wide text-base-content/50">
              Collection
            </p>
            <div id="training-collection-options" class="mt-2 flex flex-wrap gap-2">
              <%= for collection <- @collections do %>
                <.link
                  patch={training_path(@person, collection.slug, nil, @default_queue_mode, nil)}
                  id={"training-collection-#{collection.slug}"}
                  aria-current={if(collection.slug == @pack.slug, do: "page")}
                  class={[
                    "rounded px-3 py-2 text-sm font-semibold transition hover:bg-base-200",
                    if(collection.slug == @pack.slug,
                      do: "bg-base-content text-base-100 hover:bg-base-content",
                      else: "bg-base-200/50 text-base-content/70"
                    )
                  ]}
                >
                  {collection.title}
                </.link>
              <% end %>
            </div>
          </div>
        </div>
      </section>

      <div id="person-training" class="grid items-start gap-5 lg:grid-cols-[minmax(0,1fr)_20rem]">
        <section class="space-y-4">
          <div
            id="training-card-player"
            class="rounded border border-primary/20 bg-base-100 p-6 shadow-sm lg:p-7"
          >
            <%= cond do %>
              <% @loading_training -> %>
                <div id="training-card-loading" class="space-y-3">
                  <p class="flex items-center gap-2 text-xs font-semibold uppercase tracking-wide text-base-content/50">
                    <.icon name="hero-bolt" class="size-4 text-primary/70" /> Studio
                  </p>
                  <h2 id="training-card-prompt" class="text-3xl font-semibold leading-tight">
                    Loading training content
                  </h2>
                  <p class="max-w-2xl text-base text-base-content/70">
                    Preparing the selected collection and queue.
                  </p>
                </div>
              <% @training_load_failed -> %>
                <div id="training-card-error" class="space-y-3">
                  <p class="flex items-center gap-2 text-xs font-semibold uppercase tracking-wide text-error">
                    <.icon name="hero-exclamation-triangle" class="size-4" /> Studio error
                  </p>
                  <h2 id="training-card-prompt" class="text-3xl font-semibold leading-tight">
                    Could not load training content
                  </h2>
                </div>
              <% @training_complete -> %>
                <div id="training-complete" class="space-y-4">
                  <div class="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                    <div>
                      <p class="flex items-center gap-2 text-xs font-semibold uppercase tracking-wide text-base-content/50">
                        <.icon name="hero-check-circle" class="size-4 text-success" /> Studio
                      </p>
                      <h2 id="training-card-prompt" class="mt-3 text-3xl font-semibold leading-tight">
                        Training queue complete
                      </h2>
                    </div>
                    <div class="rounded border border-base-content/10 px-3 py-2 text-sm font-medium">
                      <span id="training-progress">0 / {@filtered_count}</span>
                    </div>
                  </div>

                  <p class="max-w-2xl text-base text-base-content/70">
                    This queue has no prompts left. Change category or queue mode to review answered prompts, retry pending syncs, or keep training from another collection.
                  </p>
                  <div class="flex flex-wrap gap-2">
                    <button
                      id="guided-training-start"
                      type="button"
                      data-role="start"
                      disabled
                      class="btn btn-primary gap-2 disabled:cursor-not-allowed disabled:opacity-40"
                    >
                      <.icon name="hero-microphone" class="size-4" /> Start voice
                    </button>
                    <button
                      id="guided-training-end"
                      type="button"
                      data-role="end"
                      disabled
                      class="btn btn-outline gap-2 disabled:cursor-not-allowed disabled:opacity-40"
                    >
                      <.icon name="hero-stop" class="size-4" /> End
                    </button>
                  </div>
                </div>
              <% true -> %>
                <div class="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                  <div class="min-w-0">
                    <h2
                      id="training-card-prompt"
                      class="max-w-4xl text-3xl font-semibold leading-tight lg:text-4xl"
                    >
                      {@card.prompt_text}
                    </h2>
                    <p
                      :if={present?(@card.hint_text)}
                      id="training-card-hint"
                      class="mt-3 max-w-3xl text-base text-base-content/65"
                    >
                      {@card.hint_text}
                    </p>
                    <p
                      id="training-progress"
                      class="mt-5 text-right text-sm font-medium text-base-content/50"
                    >
                      {@card_index + 1} / {@queue_total}
                    </p>
                  </div>
                </div>

                <.form
                  for={@answer_form}
                  id={"training-answer-form-#{@card.id}-#{@form_revision}"}
                  phx-change="change_answer"
                  phx-submit="accept"
                  class="mt-6 space-y-4"
                >
                  <.input
                    field={@answer_form[:transcript]}
                    type="textarea"
                    label="Transcript"
                    placeholder="Type or review the captured answer for this prompt."
                  />

                  <div class="flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between">
                    <div class="flex flex-wrap gap-2">
                      <button
                        id="guided-training-start"
                        type="button"
                        data-role="start"
                        disabled={
                          @loading_training or @training_complete or voice_active?(@voice_state)
                        }
                        class="btn btn-primary gap-2 disabled:cursor-not-allowed disabled:opacity-40"
                      >
                        <.icon name="hero-microphone" class="size-4" /> Start voice
                      </button>
                      <button
                        id="guided-training-end"
                        type="button"
                        data-role="end"
                        disabled={!voice_active?(@voice_state)}
                        class="btn btn-outline gap-2 disabled:cursor-not-allowed disabled:opacity-40"
                      >
                        <.icon name="hero-stop" class="size-4" /> End
                      </button>
                    </div>
                    <div id="training-controls" class="flex flex-wrap gap-2 lg:justify-end">
                      <button
                        id="training-accept"
                        type="submit"
                        disabled={blank_transcript?(@transcript)}
                        class="btn btn-primary gap-2 disabled:cursor-not-allowed disabled:opacity-40"
                      >
                        <.icon name="hero-check" class="size-4" /> Accept
                      </button>
                      <button
                        id="training-redo"
                        type="button"
                        phx-click="redo"
                        class="btn btn-outline gap-2"
                      >
                        <.icon name="hero-arrow-path" class="size-4" /> Redo
                      </button>
                      <button
                        id="training-skip"
                        type="button"
                        phx-click="skip"
                        class="btn btn-outline gap-2"
                      >
                        <.icon name="hero-forward" class="size-4" /> Skip
                      </button>
                    </div>
                  </div>
                </.form>

                <div
                  id="training-current-result"
                  class="mt-5 rounded border border-base-content/10 bg-base-200/35 p-4 text-sm text-base-content/75"
                >
                  <%= case @last_result do %>
                    <% :idle -> %>
                      <p>
                        Pick a prompt from the playlist, answer it, then accept the captured transcript.
                      </p>
                    <% %{intent: :answer_complete, confidence: confidence} -> %>
                      <p class="font-medium">Answer captured.</p>
                      <p class="mt-2">
                        Confidence {format_confidence(confidence)}. Say or tap Accept to write it, or Redo to try again.
                      </p>
                    <% %{intent: :answer_incomplete} -> %>
                      <p class="font-medium">Still listening.</p>
                      <p class="mt-2">That sounds incomplete, so it has not been marked ready yet.</p>
                    <% %{intent: :noise} -> %>
                      <p class="font-medium">Ignoring filler.</p>
                      <p class="mt-2">No training answer captured from that turn.</p>
                    <% %{status: :skipped, learned: learned} -> %>
                      <p>{learned}</p>
                    <% %{status: :pending, learned: learned} -> %>
                      <p class="font-medium">Pending Honcho sync.</p>
                      <p class="mt-2">{learned}</p>
                      <p
                        :if={@last_result[:accepted_answer]}
                        class="mt-2 text-xs text-base-content/50"
                      >
                        Revision {@last_result.accepted_answer.revision}
                      </p>
                    <% %{status: :failed, learned: learned} -> %>
                      <p class="font-medium">Honcho sync failed.</p>
                      <p class="mt-2">{learned}</p>
                      <p
                        :if={@last_result[:accepted_answer]}
                        class="mt-2 text-xs text-base-content/50"
                      >
                        Revision {@last_result.accepted_answer.revision}
                      </p>
                    <% %{status: :applied, learned: learned} -> %>
                      <p class="font-medium">Training evidence written.</p>
                      <p class="mt-2">{learned}</p>
                      <p
                        :if={@last_result[:accepted_answer]}
                        class="mt-2 text-xs text-base-content/50"
                      >
                        Revision {@last_result.accepted_answer.revision}
                      </p>
                    <% _other -> %>
                      <p>Waiting for the next accepted answer.</p>
                  <% end %>
                </div>
            <% end %>
          </div>

          <div
            :if={@pack && !@loading_training}
            id="guided-training-session"
            phx-hook="GuidedTrainingSession"
            phx-update="ignore"
            data-token-url={~p"/elevenlabs/speech-engine/token"}
            data-person-id={@person.id}
            data-pack-slug={@pack.slug}
            data-card-id={unless @training_complete, do: @card.id}
            data-prompt={unless @training_complete, do: @card.voice_prompt_text}
            data-honcho-session-id={@session_result[:honcho_session_id]}
            class="rounded border border-base-content/10 bg-base-100/80 p-4"
          >
            <div class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
              <div>
                <p class="text-sm font-medium">Voice training log</p>
                <p data-role="status" class="mt-1 text-sm text-base-content/60">Idle</p>
              </div>
              <button
                id="guided-training-copy-log"
                type="button"
                data-role="copy-log"
                class="btn btn-outline gap-2"
              >
                <.icon name="hero-clipboard-document" class="size-4" /> Copy log
              </button>
            </div>
            <ol
              data-role="events"
              class="mt-3 max-h-64 overflow-y-auto rounded bg-base-200/35 p-3 space-y-1 text-sm text-base-content/60"
            >
              <li>No voice events yet.</li>
            </ol>
          </div>
        </section>

        <aside
          id="training-prompt-playlist"
          class="rounded border border-base-content/10 bg-base-100 p-4 shadow-sm lg:sticky lg:top-20 lg:flex lg:h-[calc(100vh-6rem)] lg:flex-col"
        >
          <div class="flex items-start justify-between gap-3">
            <div>
              <h2 class="flex items-center gap-2 text-sm font-semibold uppercase text-base-content/60">
                <.icon name="hero-queue-list" class="size-4 text-base-content/40" /> Prompt playlist
              </h2>
              <p class="mt-1 text-sm text-base-content/55">
                Pick a prompt or start a run.
              </p>
            </div>
          </div>
          <div
            :if={@pack && !@loading_training}
            id="training-playlist-filters"
            class="mt-4 space-y-3"
          >
            <.form
              for={@category_form}
              id="training-category-form"
              phx-change="change_category"
            >
              <.input
                field={@category_form[:category]}
                id="training-category-select"
                type="select"
                label="Category"
                options={category_select_options(@pack, @category_options)}
                class="h-9 w-full rounded border border-base-content/10 bg-base-200/45 px-3 text-sm font-semibold text-base-content shadow-sm outline-none transition hover:border-base-content/20 focus:border-primary/60 focus:ring-2 focus:ring-primary/20"
              />
            </.form>
            <.form for={@queue_form} id="training-queue-mode-form" phx-change="change_queue_mode">
              <.input
                field={@queue_form[:queue]}
                id="training-queue-mode-select"
                type="select"
                label="Queue"
                options={queue_mode_options()}
                class="h-9 w-full rounded border border-base-content/10 bg-base-200/45 px-3 text-sm font-semibold text-base-content shadow-sm outline-none transition hover:border-base-content/20 focus:border-primary/60 focus:ring-2 focus:ring-primary/20"
              />
            </.form>
          </div>
          <div
            id="training-history-list"
            class="mt-4 space-y-2 lg:min-h-0 lg:flex-1 lg:overflow-y-auto lg:pr-1"
            phx-hook="TrainingPlaylist"
            phx-update="stream"
          >
            <div
              id="training-history-empty"
              class="hidden only:block rounded border border-base-content/10 bg-base-200/25 p-3 text-sm text-base-content/50"
            >
              No prompts in this scope.
            </div>
            <div
              :for={{dom_id, card} <- @streams.history_cards}
              id={dom_id}
              data-selected={card.id == @selected_card_id}
              class={[
                "rounded border p-3 text-sm transition",
                if(card.id == @selected_card_id,
                  do: "border-primary/45 bg-primary/10 shadow-sm",
                  else:
                    "border-base-content/10 bg-base-200/25 hover:border-base-content/20 hover:bg-base-200/40"
                )
              ]}
            >
              <% answer = card.answer %>
              <div
                id={"training-history-#{card.id}"}
                role="link"
                tabindex="0"
                aria-current={card.id == @selected_card_id && "true"}
                phx-click="select_card"
                phx-value-id={card.id}
                class="cursor-pointer"
              >
                <div>
                  <p class="line-clamp-3 font-medium leading-snug">{card.prompt_text}</p>
                  <span class={[
                    "mt-2 inline-flex rounded-full px-2 py-0.5 text-xs font-semibold",
                    history_badge_class(answer)
                  ]}>
                    {history_status(answer)}
                  </span>
                </div>

                <%= if answer do %>
                  <p class="mt-2 text-xs text-base-content/55">
                    Revision {answer.revision}
                  </p>
                  <p :if={answer.status != "skipped"} class="mt-2 line-clamp-3 text-base-content/75">
                    {answer.transcript}
                  </p>
                  <p :if={answer.status == "skipped"} class="mt-2 text-base-content/60">
                    Skipped locally.
                  </p>
                <% else %>
                  <p class="mt-2 text-xs text-base-content/50">No answer recorded yet.</p>
                <% end %>
              </div>

              <div class="mt-3 grid gap-2">
                <button
                  :if={answer && answer.status in ["pending", "failed"]}
                  id={"training-retry-#{answer.card_id}"}
                  type="button"
                  phx-click="retry_answer"
                  phx-value-id={answer.id}
                  class="btn btn-outline btn-sm gap-2"
                >
                  <.icon name="hero-arrow-path" class="size-4" /> Retry
                </button>
              </div>
            </div>
          </div>
        </aside>
      </div>
    </Layouts.app>
    """
  end

  defp answer_form(transcript) do
    to_form(%{"transcript" => transcript}, as: :answer)
  end

  defp append_transcript(existing, incoming) do
    existing = String.trim(existing || "")
    incoming = String.trim(incoming || "")

    cond do
      incoming == "" -> existing
      existing == "" -> incoming
      existing == incoming -> existing
      String.ends_with?(existing, incoming) -> existing
      true -> existing <> " " <> incoming
    end
  end

  defp collection_slug(%{"collection_slug" => slug}, _collections) when is_binary(slug) do
    slug
  end

  defp collection_slug(_params, collections) do
    if Enum.any?(collections, &(&1.slug == @pack_slug)) do
      @pack_slug
    else
      collections |> List.first() |> Map.fetch!(:slug)
    end
  end

  defp selected_category(category_slug, pack) when is_binary(category_slug) do
    if Enum.any?(pack.categories, &(&1.slug == category_slug)), do: category_slug
  end

  defp selected_category(_category_slug, _pack), do: nil

  defp selected_queue_mode(mode) when mode in @queue_modes, do: mode
  defp selected_queue_mode(_mode), do: @default_queue_mode

  defp category_form(category_slug) do
    to_form(%{"category" => category_slug || ""}, as: :training_category)
  end

  defp queue_form(queue_mode) do
    to_form(%{"queue" => queue_mode}, as: :training_queue)
  end

  defp category_select_options(pack, category_options) do
    [{"All categories (#{length(pack.cards)})", ""}] ++
      Enum.map(category_options, &{"#{&1.name} (#{&1.count})", &1.slug})
  end

  defp queue_mode_options do
    Enum.map(@queue_modes, &{queue_mode_label(&1), &1})
  end

  defp load_training_state(scope, person, {collection_slug, category_slug, queue_mode, card_id}) do
    pack = Training.get_pack!(collection_slug)
    selected_category = selected_category(category_slug, pack)
    training_history = Training.latest_guided_answers_by_card(scope, person, pack.slug)
    filtered_cards = filter_cards_by_category(pack.cards, selected_category)
    queue_cards = queue_cards(filtered_cards, training_history, queue_mode)
    selected_card_id = selected_card_id(card_id, queue_cards)

    %{
      pack: pack,
      selected_category: selected_category,
      queue_mode: queue_mode,
      selected_card_id: selected_card_id,
      filtered_cards: filtered_cards,
      queue_cards: queue_cards,
      category_options: category_options(pack),
      training_history: training_history,
      session_result: pending_guided_session(scope, person, pack)
    }
  end

  defp pending_guided_session(scope, person, pack) do
    %{
      status: :pending,
      reason: :preparing_session,
      honcho_session_id: Training.guided_session_id(scope.user, person, pack.slug)
    }
  end

  defp latest_history(socket, pack) do
    Training.latest_guided_answers_by_card(
      socket.assigns.current_scope,
      socket.assigns.person,
      pack.slug
    )
  end

  defp filter_cards_by_category(cards, nil), do: cards

  defp filter_cards_by_category(cards, category_slug) do
    Enum.filter(cards, &(&1.category == category_slug))
  end

  defp queue_cards(cards, _training_history, "all"), do: cards

  defp queue_cards(cards, training_history, "needs_retry") do
    Enum.filter(cards, fn card ->
      case Map.get(training_history, card.id) do
        %{status: status} when status in ["pending", "failed"] -> true
        _answer -> false
      end
    end)
  end

  defp queue_cards(cards, training_history, "unanswered") do
    Enum.reject(cards, &Map.has_key?(training_history, &1.id))
  end

  defp current_card(%{queue_cards: [], card_index: _card_index}), do: nil

  defp current_card(%{queue_cards: queue_cards, card_index: card_index}) do
    Enum.at(queue_cards, card_index) || List.last(queue_cards)
  end

  defp selected_card_id(card_id, cards) when is_binary(card_id) do
    if Enum.any?(cards, &(&1.id == card_id)), do: card_id
  end

  defp selected_card_id(_card_id, _cards), do: nil

  defp selected_card_index(cards, card_id) when is_binary(card_id) do
    Enum.find_index(cards, &(&1.id == card_id))
  end

  defp selected_card_index(_cards, _card_id), do: nil

  defp clamped_card_index(_card_index, []), do: 0

  defp clamped_card_index(card_index, queue_cards) do
    min(card_index, length(queue_cards) - 1)
  end

  defp selected_card_id_at([], _card_index), do: nil

  defp selected_card_id_at(queue_cards, card_index) do
    queue_cards
    |> Enum.at(card_index)
    |> then(&(&1 && &1.id))
  end

  defp reload_queue_after_answer(socket) do
    training_history = latest_history(socket, socket.assigns.pack)

    queue_cards =
      queue_cards(socket.assigns.filtered_cards, training_history, socket.assigns.queue_mode)

    card_index = clamped_card_index(next_card_index(socket), queue_cards)
    selected_card_id = selected_card_id_at(queue_cards, card_index)

    socket
    |> assign(:training_history, training_history)
    |> assign(:queue_cards, queue_cards)
    |> assign(:queue_total, length(queue_cards))
    |> assign(:selected_card_id, selected_card_id)
    |> assign(:card_index, card_index)
    |> assign(:training_complete, queue_cards == [])
    |> stream(:history_cards, history_cards(socket.assigns.filtered_cards, training_history),
      reset: true
    )
  end

  defp refresh_queue_after_sync(socket) do
    training_history = latest_history(socket, socket.assigns.pack)

    queue_cards =
      queue_cards(socket.assigns.filtered_cards, training_history, socket.assigns.queue_mode)

    current_card_id = current_card(socket.assigns) && current_card(socket.assigns).id
    card_index = selected_card_index(queue_cards, current_card_id) || socket.assigns.card_index
    card_index = clamped_card_index(card_index, queue_cards)
    selected_card_id = selected_card_id_at(queue_cards, card_index)

    socket
    |> assign(:training_history, training_history)
    |> assign(:queue_cards, queue_cards)
    |> assign(:queue_total, length(queue_cards))
    |> assign(:selected_card_id, selected_card_id)
    |> assign(:card_index, card_index)
    |> assign(:training_complete, queue_cards == [])
    |> stream(:history_cards, history_cards(socket.assigns.filtered_cards, training_history),
      reset: true
    )
  end

  defp select_card(socket, card_id, queue_mode) do
    queue_cards =
      queue_cards(socket.assigns.filtered_cards, socket.assigns.training_history, queue_mode)

    card_index = selected_card_index(queue_cards, card_id) || 0

    socket
    |> assign(:queue_mode, queue_mode)
    |> assign(:queue_form, queue_form(queue_mode))
    |> assign(:queue_cards, queue_cards)
    |> assign(:queue_total, length(queue_cards))
    |> assign(:selected_card_id, card_id)
    |> assign(:card_index, card_index)
    |> assign(:training_complete, queue_cards == [])
    |> assign(:transcript, "")
    |> assign(:last_result, :idle)
    |> reset_answer()
    |> stream(
      :history_cards,
      history_cards(socket.assigns.filtered_cards, socket.assigns.training_history),
      reset: true
    )
  end

  defp next_card_index(%{assigns: %{queue_mode: "all", card_index: card_index}}),
    do: card_index + 1

  defp next_card_index(%{assigns: %{card_index: card_index}}), do: card_index

  defp reset_answer(socket) do
    socket
    |> assign(:answer_form, answer_form(""))
    |> update(:form_revision, &(&1 + 1))
  end

  defp retry_flash(%{status: :applied}), do: "Training answer synced to Honcho."
  defp retry_flash(%{status: :pending}), do: "Honcho is still not configured."
  defp retry_flash(%{status: :failed}), do: "Honcho sync still failed."

  defp accepted_local_flash(true), do: "Training answer saved locally. Honcho sync is running."

  defp accepted_local_flash(false),
    do: "Training answer saved locally. Honcho sync is pending configuration."

  defp accepted_local_log(result, true) do
    "UI: accepted answer revision #{result.answer.revision}; Honcho sync queued"
  end

  defp accepted_local_log(result, false) do
    "UI: accepted answer revision #{result.answer.revision}; Honcho sync pending missing_config"
  end

  defp sync_log_message(answer_id, %{status: :applied, answer: answer}) do
    "Honcho sync applied for answer #{answer_id} revision #{answer.revision}"
  end

  defp sync_log_message(answer_id, %{status: :pending, reason: reason}) do
    "Honcho sync pending for answer #{answer_id}: #{inspect(reason)}"
  end

  defp sync_log_message(answer_id, %{status: :failed, reason: reason}) do
    "Honcho sync failed for answer #{answer_id}: #{inspect(reason)}"
  end

  defp maybe_start_honcho_sync(socket, current_scope, person, answer_id, honcho_configured?) do
    if honcho_configured? do
      start_async(socket, {:sync_guided_answer, answer_id}, fn ->
        Training.retry_guided_answer(current_scope, person, answer_id)
      end)
    else
      push_voice_log(socket, "Honcho sync pending for answer #{answer_id}: missing_config")
    end
  end

  defp blank_transcript?(transcript), do: String.trim(transcript || "") == ""

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_value), do: false

  defp format_confidence(confidence) when is_float(confidence) do
    "#{round(confidence * 100)}%"
  end

  defp format_confidence(_confidence), do: "unknown"

  defp push_read_card(socket) do
    card = current_card(socket.assigns)

    push_event(socket, "guided_training:read_card", %{
      card_id: card.id,
      prompt: card.voice_prompt_text,
      pack_slug: socket.assigns.pack.slug,
      honcho_session_id: socket.assigns.session_result[:honcho_session_id]
    })
  end

  defp maybe_push_read_card(%{assigns: %{training_complete: true}} = socket) do
    push_voice_log(socket, "UI: training queue complete")
  end

  defp maybe_push_read_card(socket), do: push_read_card(socket)

  defp maybe_push_read_card_if_voice_active(socket) do
    if voice_active?(socket.assigns.voice_state) do
      maybe_push_read_card(socket)
    else
      socket
    end
  end

  defp push_voice_log(socket, message) do
    push_event(socket, "guided_training:log", %{message: message})
  end

  defp voice_active?(state) when state in ["connecting", "connected", "speaking", "listening"],
    do: true

  defp voice_active?(_state), do: false

  defp category_options(pack) do
    counts = Enum.frequencies_by(pack.cards, & &1.category)

    Enum.map(pack.categories, fn category ->
      Map.put(category, :count, Map.get(counts, category.slug, 0))
    end)
  end

  defp history_cards(cards, training_history) do
    Enum.map(cards, fn card ->
      Map.put(card, :answer, Map.get(training_history, card.id))
    end)
  end

  defp training_path(person, collection_slug, category_slug, queue_mode, card_id) do
    query =
      %{}
      |> maybe_put_query(:category, category_slug)
      |> maybe_put_query(:queue, queue_mode)
      |> maybe_put_query(:card, card_id)

    path = ~p"/people/#{person.slug}/train/#{collection_slug}"

    case URI.encode_query(query) do
      "" -> path
      encoded -> path <> "?" <> encoded
    end
  end

  defp maybe_put_query(query, _key, nil), do: query
  defp maybe_put_query(query, _key, ""), do: query
  defp maybe_put_query(query, :queue, @default_queue_mode), do: query

  defp maybe_put_query(query, key, value) do
    Map.put(query, key, value)
  end

  defp queue_mode_label("unanswered"), do: "Unanswered"
  defp queue_mode_label("needs_retry"), do: "Needs retry"
  defp queue_mode_label("all"), do: "All prompts"

  defp history_status(nil), do: "Empty"
  defp history_status(%{status: "applied"}), do: "Synced"
  defp history_status(%{status: "pending"}), do: "Pending"
  defp history_status(%{status: "failed"}), do: "Failed"
  defp history_status(%{status: "skipped"}), do: "Skipped"

  defp history_badge_class(nil), do: "bg-base-200 text-base-content/60"
  defp history_badge_class(%{status: "applied"}), do: "bg-success/15 text-success"
  defp history_badge_class(%{status: "pending"}), do: "bg-warning/15 text-warning"
  defp history_badge_class(%{status: "failed"}), do: "bg-error/15 text-error"
  defp history_badge_class(%{status: "skipped"}), do: "bg-base-300 text-base-content/65"
end
