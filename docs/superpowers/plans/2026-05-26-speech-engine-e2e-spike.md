# Speech Engine E2E Spike Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prove that React can start an ElevenLabs Speech Engine session, ElevenLabs can call Phoenix directly, and Phoenix can return speakable turn text.

**Architecture:** Phoenix owns authenticated token creation, local voice sessions, Speech Engine WebSocket verification, and the raw Speech Engine wire protocol. The spike keeps responses hardcoded so the first live test validates lifecycle and framing before Abi/Honcho/LLM streaming is added.

**Tech Stack:** Phoenix 1.8, Req, WebSock/Bandit, ElevenLabs Speech Engine wire protocol.

---

### Task 1: Phoenix Speech Engine Surface

**Files:**
- Create: `lib/ear_flips/eleven_labs/client.ex`
- Create: `lib/ear_flips_web/controllers/eleven_labs_speech_engine_api_controller.ex`
- Modify: `lib/ear_flips_web/router.ex`
- Modify: `config/runtime.exs`
- Modify: `.env.example`
- Test: `test/ear_flips/eleven_labs/client_test.exs`
- Test: `test/ear_flips_web/controllers/eleven_labs_speech_engine_api_controller_test.exs`

- [x] Add an ElevenLabs Req client for conversation tokens.
- [x] Add authenticated token creation that starts a pending `voice_sessions` row.
- [x] Add internal init, turn, and close endpoints protected by `SPEECH_ENGINE_INTERNAL_TOKEN` as a fallback seam.
- [x] Test token creation, internal authorization, turn text, conversation binding, and close handling.

### Task 2: Pure Phoenix Speech Engine WebSocket

**Files:**
- Create: `lib/ear_flips/eleven_labs/speech_engine_auth.ex`
- Modify: `lib/ear_flips_web/controllers/eleven_labs_speech_engine_controller.ex`
- Modify: `lib/ear_flips_web/eleven_labs_speech_engine_socket.ex`
- Test: `test/ear_flips/eleven_labs/speech_engine_auth_test.exs`
- Test: `test/ear_flips_web/eleven_labs_speech_engine_socket_test.exs`

- [x] Verify the `X-Elevenlabs-Speech-Engine-Authorization` JWT using HS256 with the SHA-256 hash of the ElevenLabs API key.
- [x] Handle incoming `init`, `user_transcript`, `ping`, `close`, and `error` messages.
- [x] Send `agent_response` frames with matching `event_id` and final markers.
- [x] Send `pong` for `ping`.
- [x] Bind pending `voice_sessions` rows when `voice_session_id` is present as a WebSocket query param.

### Task 3: Spike Notes and Verification

**Files:**
- Create: `docs/spikes/speech-engine-e2e.md`
- Modify: `docs/handoff-current-state.md`

- [x] Document the pure Phoenix spike purpose, environment, run steps, success criteria, and known correlation gap.
- [x] Run focused Phoenix tests.
- [x] Run `mix precommit`.
