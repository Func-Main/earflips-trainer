// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/ear_flips"
import {Conversation} from "@elevenlabs/client"
import topbar from "../vendor/topbar"

const VoiceTestSession = {
  mounted() {
    this.conversation = null
    this.startButton = this.el.querySelector("[data-role='start']")
    this.endButton = this.el.querySelector("[data-role='end']")
    this.statusEl = this.el.querySelector("[data-role='status']")
    this.eventsEl = this.el.querySelector("[data-role='events']")
    this.modelSelect = this.el.querySelector("[data-role='openai-model']")
    this.reasoningSelect = this.el.querySelector("[data-role='openai-reasoning-effort']")
    this.maxTokensInput = this.el.querySelector("[data-role='openai-max-tokens']")

    this.startButton?.addEventListener("click", () => this.startSession())
    this.endButton?.addEventListener("click", () => this.endSession())
    this.modelSelect?.addEventListener("change", () => this.refreshEngineBadges())
    this.reasoningSelect?.addEventListener("change", () => this.refreshEngineBadges())
    this.refreshEngineBadges()
  },

  destroyed() {
    this.endSession()
  },

  async startSession() {
    if (this.conversation) return

    this.sessionStartedAt = performance.now()
    this.setBusy(true)
    this.setStatus("Requesting microphone access...")
    this.clearEvents()

    try {
      const micStartedAt = performance.now()
      const stream = await navigator.mediaDevices.getUserMedia({audio: true})
      stream.getTracks().forEach(track => track.stop())
      this.appendEvent(`Microphone ready (${formatDuration(performance.now() - micStartedAt)})`)

      this.setStatus("Creating conversation token...")
      const tokenStartedAt = performance.now()
      const tokenResponse = await fetch(this.el.dataset.tokenUrl, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "x-csrf-token": document.querySelector("meta[name='csrf-token']").getAttribute("content"),
        },
        body: JSON.stringify({
          person_id: this.el.dataset.personId,
          mode: this.el.dataset.mode || "test",
          openai_model: this.modelSelect?.value,
          openai_reasoning_effort: this.reasoningSelect?.value,
          openai_max_tokens: this.maxTokensInput?.value,
        }),
      })

      const tokenBody = await tokenResponse.json()

      if (!tokenResponse.ok) {
        throw new Error(tokenBody.error || "Could not create a conversation token")
      }

      this.appendEvent(`Conversation token ready (${formatDuration(performance.now() - tokenStartedAt)})`)
      this.appendEvent(`Voice session ${tokenBody.voice_session_id}`)

      if (tokenBody.voice_id) {
        this.appendEvent(`Voice ${tokenBody.voice_id}`)
      }
      this.appendEvent(
        `Engine ${this.modelSelect?.value || "default"} · thinking ${this.reasoningSelect?.value || "default"} · ${this.maxTokensInput?.value || "default"} tokens`,
      )
      this.setStatus("Connecting to ElevenLabs...")
      this.voiceSessionId = tokenBody.voice_session_id

      const elevenLabsStartedAt = performance.now()
      this.conversation = await Conversation.startSession({
        conversationToken: tokenBody.conversation_token,
        userId: tokenBody.voice_session_id,
        onConnect: () => {
          this.setStatus("Connected. Speak into the microphone.", {
            elapsedMs: performance.now() - this.sessionStartedAt,
          })
          this.appendEvent(`Connected (${formatDuration(performance.now() - elevenLabsStartedAt)})`)
        },
        onDisconnect: details => {
          const reason = details?.reason ? ` · ${details.reason}` : ""
          const message = details?.message ? ` · ${details.message}` : ""
          const closeCode = details?.closeCode ? ` · code ${details.closeCode}` : ""
          const closeReason = details?.closeReason ? ` · ${details.closeReason}` : ""
          const context = details?.context ? ` · ${formatVoiceEvent(details.context)}` : ""

          this.setStatus(`Disconnected${reason}`, {elapsedMs: performance.now() - this.sessionStartedAt})
          this.appendEvent(
            `Disconnected (${formatDuration(performance.now() - this.sessionStartedAt)})${reason}${message}${closeCode}${closeReason}${context}`,
          )
          this.conversation = null
          this.setBusy(false)
        },
        onMessage: message => {
          this.appendVoiceEvent(message)
        },
        onError: (error, context) => {
          const message = error?.message || error
          const suffix = context ? ` · ${formatVoiceEvent(context)}` : ""

          this.appendEvent(`Error: ${message}${suffix}`)
          this.setStatus("Error")
        },
        onStatusChange: status => {
          this.appendEvent(`Status: ${formatVoiceEvent(status)}`)
        },
        onModeChange: mode => {
          this.appendEvent(`Mode: ${formatVoiceEvent(mode)}`)
        },
        onDebug: info => {
          this.appendEvent(`Debug: ${formatVoiceEvent(info)}`)
        },
      })

      if (this.conversation.getId) {
        const conversationId = this.conversation.getId()
        this.appendEvent(`Conversation ${conversationId}`)
        await this.bindConversation(tokenBody.voice_session_id, conversationId)
      }
    } catch (error) {
      this.appendEvent(`Error: ${error.message || error}`)
      this.setStatus("Could not start", {elapsedMs: performance.now() - this.sessionStartedAt})
      this.conversation = null
      this.setBusy(false)
    }
  },

  async bindConversation(voiceSessionId, conversationId) {
    if (!voiceSessionId || !conversationId) return

    const bindStartedAt = performance.now()
    const response = await fetch("/elevenlabs/speech-engine/bind", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-csrf-token": document.querySelector("meta[name='csrf-token']").getAttribute("content"),
      },
      body: JSON.stringify({
        voice_session_id: voiceSessionId,
        conversation_id: conversationId,
      }),
    })

    if (!response.ok) {
      const body = await response.json().catch(() => ({}))
      throw new Error(body.error || "Could not bind the conversation")
    }

    this.appendEvent(`Conversation bound to Phoenix (${formatDuration(performance.now() - bindStartedAt)})`)
  },

  async endSession() {
    if (!this.conversation) return

    const conversation = this.conversation
    this.conversation = null
    this.setStatus("Ending...", {elapsedMs: performance.now() - this.sessionStartedAt})

    try {
      await conversation.endSession()
    } catch (error) {
      this.appendEvent(`End error: ${error.message || error}`)
    } finally {
      this.setStatus("Ended", {elapsedMs: performance.now() - this.sessionStartedAt})
      this.setBusy(false)
    }
  },

  setBusy(active) {
    if (this.startButton) this.startButton.disabled = active
    if (this.endButton) this.endButton.disabled = !active
    if (this.modelSelect) this.modelSelect.disabled = active
    if (this.reasoningSelect) this.reasoningSelect.disabled = active
    if (this.maxTokensInput) this.maxTokensInput.disabled = active
  },

  refreshEngineBadges() {
    const modelBadge = document.getElementById("voice-openai-model")
    const reasoningBadge = document.getElementById("voice-openai-reasoning-effort")

    if (modelBadge && this.modelSelect) {
      modelBadge.textContent = this.modelSelect.value
    }

    if (reasoningBadge && this.reasoningSelect) {
      reasoningBadge.textContent = `thinking ${this.reasoningSelect.value}`
    }
  },

  setStatus(status, metadata = {}) {
    const timestamp = formatTimestamp(new Date())
    const elapsed = Number.isFinite(metadata.elapsedMs)
      ? ` · +${formatDuration(metadata.elapsedMs)}`
      : ""

    this.statusEl.textContent = `${status} · ${timestamp}${elapsed}`
  },

  clearEvents() {
    this.eventsEl.replaceChildren()
  },

  appendEvent(event) {
    const item = document.createElement("li")
    item.textContent = `${formatTimestamp(new Date())} · ${event}`
    this.eventsEl.prepend(item)
  },

  appendVoiceEvent(event) {
    if (event && typeof event === "object" && (event.source || event.role || event.message)) {
      const item = document.createElement("li")
      const source = event.source === "ai" || event.role === "agent" ? "Abi" : "You"

      item.className = source === "Abi" ? "rounded bg-base-100 p-2" : "rounded bg-base-200/60 p-2"

      const label = document.createElement("span")
      label.className = "block text-xs font-semibold uppercase tracking-wide text-base-content/50"
      label.textContent = `${source} · ${formatTimestamp(new Date())}`

      const message = document.createElement("span")
      message.className = "mt-1 block whitespace-pre-wrap"
      message.textContent = event.message || formatVoiceEvent(event)

      item.append(label, message)
      this.eventsEl.prepend(item)
      return
    }

    this.appendEvent(formatVoiceEvent(event))
  },
}

const GUIDED_TRAINING_CONTROL_PREFIX = "[EARFLIPS_GUIDED_TRAINING_CONTROL]"

const TrainingPlaylist = {
  mounted() {
    this.scrollSelectedToTop()
  },

  updated() {
    this.scrollSelectedToTop()
  },

  scrollSelectedToTop() {
    const selected = this.el.querySelector("[data-selected]")

    if (!selected) return

    this.el.scrollTo({
      top: selected.offsetTop - this.el.offsetTop,
      behavior: "smooth",
    })
  },
}

const GuidedTrainingSession = {
  mounted() {
    this.conversation = null
    this.pendingReadCard = false
    this.readCardTimer = null
    this.voiceMode = "ready"
    this.voiceSessionId = null
    this.currentCard = this.cardFromDataset()
    this.startButton = document.getElementById("guided-training-start")
    this.endButton = document.getElementById("guided-training-end")
    this.copyLogButton = this.el.querySelector("[data-role='copy-log']")
    this.statusEl = this.el.querySelector("[data-role='status']")
    this.eventsEl = this.el.querySelector("[data-role='events']")

    this.clickHandler = event => {
      const startButton = event.target.closest("#guided-training-start")
      const endButton = event.target.closest("#guided-training-end")

      if (startButton && !startButton.disabled) {
        event.preventDefault()
        this.startSession()
      }

      if (endButton && !endButton.disabled) {
        event.preventDefault()
        this.endSession()
      }
    }

    document.addEventListener("click", this.clickHandler)
    this.copyLogButton?.addEventListener("click", () => this.copyLog())

    this.handleEvent("guided_training:read_card", card => {
      this.currentCard = {
        cardId: card.card_id,
        prompt: card.prompt,
        packSlug: card.pack_slug,
        honchoSessionId: card.honcho_session_id,
      }
      this.queueReadCurrentCard()
    })

    this.handleEvent("guided_training:log", event => {
      if (event?.message) this.appendEvent(event.message)
    })
  },

  updated() {
    this.currentCard = this.cardFromDataset()
    this.setBusy(Boolean(this.conversation))
  },

  destroyed() {
    if (this.readCardTimer) clearTimeout(this.readCardTimer)
    if (this.clickHandler) document.removeEventListener("click", this.clickHandler)
    this.endSession()
  },

  cardFromDataset() {
    return {
      cardId: this.el.dataset.cardId,
      prompt: this.el.dataset.prompt,
      packSlug: this.el.dataset.packSlug,
      honchoSessionId: this.el.dataset.honchoSessionId,
    }
  },

  async startSession() {
    if (this.conversation) return

    this.sessionStartedAt = performance.now()
    this.setBusy(true)
    this.setStatus("Requesting microphone access...")
    this.clearEvents()

    try {
      const stream = await navigator.mediaDevices.getUserMedia({audio: true})
      stream.getTracks().forEach(track => track.stop())
      this.appendEvent("Microphone ready")

      const tokenResponse = await fetch(this.el.dataset.tokenUrl, {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "x-csrf-token": document.querySelector("meta[name='csrf-token']").getAttribute("content"),
        },
        body: JSON.stringify({
          person_id: this.el.dataset.personId,
          mode: "guided_training",
          pack_slug: this.currentCard.packSlug,
          card_id: this.currentCard.cardId,
          prompt_text: this.currentCard.prompt,
          honcho_session_id: this.currentCard.honchoSessionId,
        }),
      })

      const tokenBody = await tokenResponse.json()

      if (!tokenResponse.ok) {
        throw new Error(tokenBody.error || "Could not create a conversation token")
      }

      this.voiceSessionId = tokenBody.voice_session_id
      this.appendEvent(`Voice session ${this.voiceSessionId}`)
      this.setStatus("Connecting to ElevenLabs...")
      this.pushEvent("voice_state", {state: "connecting"})

      this.conversation = await Conversation.startSession({
        conversationToken: tokenBody.conversation_token,
        userId: tokenBody.voice_session_id,
        onConnect: () => {
          this.voiceMode = "connected"
          this.setStatus("Connected. Reading the current card.")
          this.appendEvent("Connected")
          this.pushEvent("voice_state", {state: "connected"})
          this.pendingReadCard = true
        },
        onDisconnect: details => {
          const reason = details?.reason ? ` · ${details.reason}` : ""
          this.setStatus(`Disconnected${reason}`)
          this.appendEvent(`Disconnected${reason}`)
          this.conversation = null
          this.voiceMode = "ready"
          this.setBusy(false)
          this.pushEvent("voice_state", {state: "ready"})
        },
        onMessage: message => {
          this.handleVoiceMessage(message)
        },
        onError: (error, context) => {
          const message = error?.message || error
          const suffix = context ? ` · ${formatVoiceEvent(context)}` : ""
          this.appendEvent(`Error: ${message}${suffix}`)
          this.setStatus("Error")
          this.pushEvent("voice_state", {state: "error"})
        },
        onStatusChange: status => {
          this.appendEvent(`Status: ${formatVoiceEvent(status)}`)
        },
        onModeChange: mode => {
          this.appendEvent(`Mode: ${formatVoiceEvent(mode)}`)
          const state = mode?.mode || mode
          if (typeof state === "string") {
            this.voiceMode = state
            this.pushEvent("voice_state", {state})
            if (this.pendingReadCard && this.canReadCurrentCard()) this.queueReadCurrentCard()
          }
        },
      })

      if (this.conversation.getId) {
        await this.bindConversation(tokenBody.voice_session_id, this.conversation.getId())
      }

      if (this.pendingReadCard) {
        this.queueReadCurrentCard()
      }
    } catch (error) {
      this.appendEvent(`Error: ${error.message || error}`)
      this.setStatus("Could not start")
      this.conversation = null
      this.voiceMode = "ready"
      this.setBusy(false)
      this.pushEvent("voice_state", {state: "ready"})
    }
  },

  async bindConversation(voiceSessionId, conversationId) {
    if (!voiceSessionId || !conversationId) return

    const response = await fetch("/elevenlabs/speech-engine/bind", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-csrf-token": document.querySelector("meta[name='csrf-token']").getAttribute("content"),
      },
      body: JSON.stringify({
        voice_session_id: voiceSessionId,
        conversation_id: conversationId,
      }),
    })

    if (!response.ok) {
      const body = await response.json().catch(() => ({}))
      throw new Error(body.error || "Could not bind the conversation")
    }

    this.appendEvent("Conversation bound to Phoenix")
  },

  async endSession() {
    if (!this.conversation) return

    const conversation = this.conversation
    this.conversation = null
    this.voiceMode = "ready"
    this.setStatus("Ending...")

    try {
      await conversation.endSession()
    } catch (error) {
      this.appendEvent(`End error: ${error.message || error}`)
    } finally {
      this.setStatus("Ended")
      this.setBusy(false)
      this.pushEvent("voice_state", {state: "ready"})
    }
  },

  queueReadCurrentCard() {
    this.pendingReadCard = true

    if (this.readCardTimer) clearTimeout(this.readCardTimer)

    this.readCardTimer = setTimeout(() => {
      this.readCardTimer = null

      if (!this.canReadCurrentCard()) return

      this.pendingReadCard = false
      this.readCurrentCard()
    }, 300)
  },

  canReadCurrentCard() {
    return Boolean(
      this.conversation &&
        this.currentCard?.prompt &&
        ["connected", "listening"].includes(this.voiceMode),
    )
  },

  readCurrentCard() {
    if (!this.conversation) {
      this.appendEvent("Read card queued until voice is connected")
      this.pendingReadCard = true
      return
    }

    if (!this.currentCard?.prompt) {
      this.appendEvent("Read card skipped: missing prompt")
      return
    }

    const prompt = this.currentCard.prompt
    const cardId = this.currentCard.cardId

    this.appendEvent(`Read card: ${prompt}`)

    if (this.conversation.sendContextualUpdate) {
      this.conversation.sendContextualUpdate(
        `Current guided training card ${cardId}: ${prompt}`,
        {contextId: `guided-training-${cardId}`},
      )
    }

    if (this.conversation.sendUserMessage) {
      this.conversation.sendUserMessage(
        `${GUIDED_TRAINING_CONTROL_PREFIX}\nCommand: read_card\nCard ID: ${cardId}\nPrompt: ${prompt}`,
      )
    } else {
      this.appendEvent("Read card skipped: sendUserMessage unavailable")
    }
  },

  handleVoiceMessage(event) {
    if (event && typeof event === "object" && (event.source || event.role || event.message)) {
      const message = event.message || event.content || ""
      const source = event.source === "ai" || event.role === "agent" ? "Dan" : "You"

      if (message.startsWith(GUIDED_TRAINING_CONTROL_PREFIX)) return

      this.appendEvent(`${source}: ${message || formatVoiceEvent(event)}`)

      if (source === "You" && message.trim() !== "") {
        this.handlePossibleTranscript(message)
      }

      return
    }

    this.appendEvent(formatVoiceEvent(event))
  },

  handlePossibleTranscript(message) {
    const command = spokenControl(message)

    if (command) {
      this.pushEvent("voice_control", {command})
    } else if (isTranscriptFragment(message)) {
      this.appendTranscript(message)
      this.pushEvent("voice_transcript", {transcript: message})
    }
  },

  appendTranscript(message) {
    const textarea = document.querySelector("form[id^='training-answer-form-'] textarea")

    if (!textarea) return

    const existing = textarea.value.trim()
    const incoming = message.trim()

    if (!incoming || existing === incoming || existing.endsWith(incoming)) return

    textarea.value = existing ? `${existing} ${incoming}` : incoming
    textarea.dispatchEvent(new Event("input", {bubbles: true}))
  },

  setBusy(active) {
    this.refreshButtons()
    if (this.startButton) this.startButton.disabled = active
    if (this.endButton) this.endButton.disabled = !active
  },

  refreshButtons() {
    this.startButton = document.getElementById("guided-training-start")
    this.endButton = document.getElementById("guided-training-end")
  },

  setStatus(status) {
    this.statusEl.textContent = `${status} · ${formatTimestamp(new Date())}`
  },

  clearEvents() {
    this.eventsEl.replaceChildren()
  },

  appendEvent(event) {
    const item = document.createElement("li")
    item.textContent = `${formatTimestamp(new Date())} · ${event}`
    this.eventsEl.prepend(item)
  },

  async copyLog() {
    const text = Array.from(this.eventsEl.querySelectorAll("li"))
      .map(item => item.textContent.trim())
      .filter(Boolean)
      .join("\n")

    if (!text) {
      this.appendEvent("Copy skipped: log is empty")
      return
    }

    try {
      await navigator.clipboard.writeText(text)
      this.appendEvent("Copied log to clipboard")
    } catch (_error) {
      this.appendEvent("Copy failed: browser clipboard permission denied")
    }
  },
}

function spokenControl(message) {
  const normalized = message.trim().toLowerCase().replace(/[.!?]+$/g, "")

  if (["redo", "redo that", "try again", "start again"].includes(normalized)) return "redo"
  if (["skip", "skip this", "skip card"].includes(normalized)) return "skip"
  if (["next", "next card", "move on"].includes(normalized)) return "next"

  return null
}

function isTranscriptFragment(message) {
  const normalized = message.trim()

  return normalized !== "" && !/^[.\s]+$/.test(normalized)
}

function formatTimestamp(date) {
  return date.toLocaleTimeString([], {
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    fractionalSecondDigits: 3,
  })
}

function formatDuration(ms) {
  if (!Number.isFinite(ms)) return "0ms"
  if (ms < 1000) return `${Math.round(ms)}ms`
  return `${(ms / 1000).toFixed(2)}s`
}

function formatVoiceEvent(event) {
  if (typeof event === "string") return event

  try {
    return JSON.stringify(event)
  } catch (_error) {
    return String(event)
  }
}

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, VoiceTestSession, GuidedTrainingSession, TrainingPlaylist},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}
