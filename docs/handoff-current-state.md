# EarFlips Handoff: Current State and Plan

Last updated: 2026-05-26

## What This App Is

EarFlips is the Phoenix rebuild of the AI personality trainer/admin surface. The current focus is managing people/personas, inspecting Honcho memory, and driving live ElevenLabs Speech Engine conversations through Phoenix.

The first seeded personality is Abi. The first global super admin is configured through seed env vars, and a separate Abi-scoped admin can be seeded with owner access to Abi.

## Current Admin Model

Authentication is Phoenix generated auth with `EarFlips.Accounts.Scope`.

User roles:

- `super_admin`: global access to every person. Super admins should not need rows in `person_authorizations`.
- `user`: access only through `person_authorizations`.

Person authorization roles:

- `owner`: can manage a person and grant/revoke access.
- `author`: can edit the person.
- `tester`: can inspect/use, but not edit.
- `viewer`: read-only.

The app follows the Phoenix scopes pattern: route access goes through the authenticated LiveView session, and context functions accept `current_scope`.

## Database ID Model

The app now uses UUID-style Ecto binary IDs instead of integer IDs.

Implemented as:

- `@primary_key {:id, :binary_id, autogenerate: true}`
- `@foreign_key_type :binary_id`
- migrations use `create table(..., primary_key: false)` plus `add :id, :binary_id, primary_key: true`
- foreign keys use `references(..., type: :binary_id, ...)`

This applies to:

- `users`
- `users_tokens`
- `people`
- `person_authorizations`
- `voice_sessions`

Both test and dev databases were reset after the conversion. The dev DB was recreated and seeded. The running Phoenix server was stopped to release DB connections, so restart it after sourcing `.env`.

## Implemented Screens

Routes currently implemented:

- `/people`: scoped people index.
- `/people/new`: create a person.
- `/people/:id`: person detail, including access management.
- `/people/:id/edit`: edit a person.
- `/memory?person_id=:id`: Honcho memory inspection.
- `/voice-sessions`: scoped voice session list.
- `/voice-sessions/test?person_id=:id`: authenticated browser microphone test for ElevenLabs Speech Engine.

The UI is intentionally basic admin tooling for now, not a public product UI.

## Honcho Integration State

Runtime config lives in `config/runtime.exs`:

- `HONCHO_API_KEY`
- `HONCHO_WORKSPACE_ID`
- `HONCHO_BASE_URL`

For local dev, `.env` should be sourced before starting Phoenix:

```sh
set -a && source .env && set +a && mix phx.server
```

The expected Honcho base URL is:

```sh
HONCHO_BASE_URL=https://api.honcho.dev/v3
```

There is a small read-only-ish client at:

- `lib/ear_flips/honcho/client.ex`

It currently supports:

- `get_peer_context/2`: reads `GET /v3/workspaces/{workspace_id}/peers/{peer_id}/context`
- `get_or_create_peer/3`: calls `POST /v3/workspaces/{workspace_id}/peers`
- `set_peer_card/3`: calls `PUT /v3/workspaces/{workspace_id}/peers/{peer_id}/card`
- `inspect_person_memory/3`: loads master memory for a person if `honcho_person_id` is set.

The Memory page can create a missing Honcho peer from the admin UI. It uses the local person slug as the Honcho peer ID. For Abi, that means:

```text
Person slug: abi
Honcho peer ID: abi
```

Abi's peer was created successfully and the Memory page loads Honcho context. Abi now has an initial master peer card saved in Honcho:

```json
{
  "peer_card": [
    "Name: Abi",
    "Role: Abi is the first seed personality for the EarFlips personality authoring MVP.",
    "Purpose: Help admins build, inspect, and improve AI personality behavior with clear, grounded feedback.",
    "Tone: Warm, direct, playful, attentive, and practical.",
    "Style: Prefer concise guidance, good questions, and concrete next steps over vague encouragement.",
    "Boundary: Abi master memory contains stable identity and behavior guidance only, not private context from individual users.",
    "Memory scope: User-specific interactions with Abi must be stored as relationship/session memory, separate from Abi master memory.",
    "Instruction: When helping with personality design, distinguish authoring changes from test-user relationship memory."
  ],
  "peer_id": "abi",
  "representation": "",
  "target_id": "abi"
}
```

The Memory page now has a master peer-card editor. It treats the textarea as one durable fact per line and replaces the full Honcho peer card on save. It also renders current peer-card facts and representation in friendlier sections above the raw JSON.

## Important Design Decision So Far

There are two separate memory concepts:

- Abi master memory: stable identity/personality memory for Abi herself. This is tied to Abi's Honcho peer ID.
- User plus Abi relationship memory: user-specific context from a specific user's interactions with Abi.

The current app has implemented master-peer inspection and master peer-card editing. Relationship memory is deliberately shown as `Pending peer layout` until the peer/session model is chosen.

Do not collapse all users into Abi's master memory. User-specific interactions should eventually be scoped separately.

## Environment and Seeds

`.env.example` and `.env` use `export` so local shell sourcing is less annoying.

Seed-related env vars:

- `SEED_SUPER_ADMIN_EMAIL`
- `SEED_SUPER_ADMIN_PASSWORD`
- `SEED_ABI_ADMIN_EMAIL`
- `SEED_ABI_ADMIN_PASSWORD`
- `SEED_DAN_ADMIN_EMAIL`
- `SEED_DAN_ADMIN_PASSWORD`
- `SEED_ABI_NAME`
- `SEED_ABI_SLUG`
- `SEED_ABI_HONCHO_PERSON_ID`
- `SEED_DAN_NAME`
- `SEED_DAN_SLUG`
- `SEED_DAN_HONCHO_PERSON_ID`
- `SEED_DAN_VOICE_ID`
- `SEED_DAN_SPEECH_ENGINE_ID`

Super admin seed behavior:

- Upserts the super admin user.
- Does not create person authorization rows for the super admin.
- Super admin access comes from scope.

Abi admin seed behavior:

- Upserts the Abi admin as a normal user.
- Grants `owner` authorization on Abi.

## Verification State

Most recent full check:

```text
mix precommit
187 tests, 0 failures
```

Focused tests added/updated around:

- Honcho client missing config / missing peer / context read / peer creation.
- Honcho peer-card replacement.
- Memory LiveView missing peer state.
- Memory LiveView create-peer flow with a stubbed Honcho request.
- Memory LiveView peer-card save flow with a stubbed Honcho request.
- Auth redirect after login to `/people`.
- People index row-level navigation.
- Person detail voice actions for `author` and `test` mode sessions.
- Author-mode voice sessions are hidden/rejected unless the user is a super admin, owner, or author for that person.
- ElevenLabs conversation token client.
- ElevenLabs Speech Engine JWT verification.
- Raw Phoenix Speech Engine WebSocket protocol handling.
- `req_llm` backed OpenAI client.
- Read-only Speech Engine agent loop with Honcho/person context, per-session engine options, and debug fallback.
- UUID/binary ID behavior and order-independent tests where integer ID ordering used to leak in.

## UX State

- Login fallback now redirects to `/people`.
- `/people` rows are clickable, not only the person name.
- `/people/:id` has a breadcrumb-style `People / Person` navigation row, a single trailing `Edit` action, and voice launch actions for:
  - `Train Abi` / author mode (`mode=author`, visible only to super admins, owners, and authors)
  - `Talk as a user` / test mode (`mode=test`)
- `/memory?person_id=:id` has light icon embellishment using the Phoenix `<.icon>` component.
- `/voice-sessions` is now a scoped session history/audit list. New conversations are launched from a person detail page.
- `/voice-sessions/test` uses the ElevenLabs browser client to request mic access, mint a Phoenix conversation token, start a session, and show timestamped connection/message events. It accepts `person_id` and `mode` query params and passes the selected mode to the token endpoint. If a tester requests `mode=author`, the UI falls back to `mode=test`.
- `/voice-sessions/test` also exposes per-session engine controls for model, thinking budget, and max output tokens. Current allowlist:
  - Models: `gpt-5-nano`, `gpt-5-mini`, `gpt-5`
  - Thinking: `minimal`, `low`, `medium`, `high`
  - Tokens: `40..500`, default `120`
- Voice session history displays the selected engine, e.g. `gpt-5-nano · minimal`.
- The Memory page remains inside the authenticated router scope:
  - `scope "/", EarFlipsWeb`
  - `pipe_through [:browser, :require_authenticated_user]`
  - `live_session :require_authenticated_user`

## ElevenLabs / Speech Engine State

There is a raw WebSocket endpoint at:

- `/ws/elevenlabs/speech-engine`

Implemented files:

- `lib/ear_flips_web/controllers/eleven_labs_speech_engine_controller.ex`
- `lib/ear_flips_web/eleven_labs_speech_engine_socket.ex`

Current behavior:

- Upgrades a generic WebSocket connection.
- Verifies ElevenLabs Speech Engine upgrade requests with the documented JWT header.
- Tracks `conversation_id`.
- Binds the ElevenLabs conversation id to an existing `voice_sessions` row when possible.
- Handles documented Speech Engine wire messages:
  - incoming `init`, `user_transcript`, `ping`, `close`, and `error`
  - outgoing `agent_response` and `pong`
- Responds to transcript turns through `EarFlips.Speech.Agent` when a local `voice_session` is bound.
- Falls back to hardcoded speakable text when no local voice session is bound or OpenAI is not configured.
- On socket termination, finishes the `voice_session` and stores transcript events.

Important clarification:

- If the hack requires **ElevenLabs Speech Engine**, the app should use Speech Engine specifically rather than the fully hosted ElevenAgents path.
- Speech Engine means ElevenLabs handles speech-to-text, text-to-speech, turn-taking, and interruption handling, while our Phoenix backend provides the LLM/personality logic.
- A native mobile app can still be part of this. The likely shape is native mobile captures/plays audio through ElevenLabs, while Speech Engine connects to our Phoenix WebSocket for agent brain responses.
- The current socket now has a first read-only Speech Engine backend loop. It is non-streaming and does not write memory yet.

## OpenAI / req_llm State

Runtime config lives in `config/runtime.exs`:

- `OPENAI_API_KEY`
- `OPENAI_MODEL`
- `OPENAI_BASE_URL`
- `OPENAI_REASONING_EFFORT`
- `OPENAI_MAX_TOKENS`

Current local defaults:

```text
OPENAI_MODEL=gpt-5-nano
OPENAI_REASONING_EFFORT=minimal
OPENAI_MAX_TOKENS=120
```

OpenAI calls go through `agentjido/req_llm`, not a hand-rolled Responses API request. The wrapper is:

- `lib/ear_flips/open_ai/client.ex`

Important implementation details:

- Model IDs are passed to `req_llm` as `openai:<model>`, e.g. `openai:gpt-5-nano`.
- `max_tokens` is passed top-level and `req_llm` handles OpenAI's reasoning-model translation.
- `reasoning_effort` is passed top-level, not under `provider_options`.
- For GPT-5 family models, the lowest valid thinking setting is `minimal`, not `none`.

Per-session overrides are validated and stored in `voice_sessions.metadata`:

```json
{
  "openai": {
    "model": "gpt-5-nano",
    "reasoning_effort": "minimal",
    "max_tokens": 120
  }
}
```

The speech agent merges these session overrides into the default OpenAI config for each turn.

Speech Engine end-to-end spike work is complete. The proven shape is:

```text
Phoenix LiveView browser hook -> Phoenix token endpoint -> ElevenLabs Speech Engine -> Phoenix WebSocket -> ElevenLabs speech
```

New spike files:

- `docs/spikes/speech-engine-e2e.md`
- `lib/ear_flips/eleven_labs/client.ex`
- `lib/ear_flips/eleven_labs/speech_engine_auth.ex`
- `lib/ear_flips_web/controllers/eleven_labs_speech_engine_api_controller.ex`
- `lib/ear_flips_web/live/admin_live/voice_session_test.ex`
- `assets/js/app.js` now imports `@elevenlabs/client` and registers the `VoiceTestSession` LiveView hook.

New spike endpoints:

- `POST /elevenlabs/speech-engine/token`
  - Authenticated browser route in the existing `live_session :require_authenticated_user` scope's surrounding authenticated controller scope.
  - This belongs there because only logged-in admins/testers should create local `voice_sessions` rows and mint ElevenLabs conversation tokens for scoped people.
  - Enforces mode permissions server-side: `author` mode requires super admin, owner, or author access; `test` mode requires normal scoped person access.
- `POST /internal/elevenlabs/speech-engine/init`
- `POST /internal/elevenlabs/speech-engine/turn`
- `POST /internal/elevenlabs/speech-engine/close`
  - API-pipeline internal routes protected by `SPEECH_ENGINE_INTERNAL_TOKEN`.
  - These are retained as an internal seam for tests and future adapter fallback, but the preferred Speech Engine backend path is now the raw Phoenix WebSocket.

Current backend behavior:

- Browser sessions bind to Phoenix by posting the ElevenLabs `conversation_id` after the ElevenLabs browser client starts. Phoenix can then bind the local `voice_session` by `conversation_id` when Speech Engine sends `init` / transcript turns.
- The Phoenix socket and turn endpoint now use a first read-only agent loop when a `voice_session` is bound:
  - Loads local person profile fields.
  - Attempts to load Honcho master context for the person.
  - Builds mode-specific instructions for `author` and `test`.
  - Calls OpenAI through `req_llm`.
  - Sends the generated text back as a full `agent_response`.
- If OpenAI is not configured or the LLM call fails, the agent falls back to the old hardcoded speakable response so the Speech Engine protocol can still be debugged locally.
- The response is non-streaming for now: one complete LLM response per transcript turn. Streaming text chunks back to ElevenLabs remains future work if latency requires it.
- The agent loop is read-only for memory. It does not write authoring or relationship memory to Honcho yet.

Live external verification completed:

- A real ElevenLabs Speech Engine resource was created for local Phoenix via ngrok.
- Speech Engine ID: `seng_4301kshvrnkmfeqtvvrwgwwnd45s`
- Upstream URL used: `wss://funcmain.eu.ngrok.io/ws/elevenlabs/speech-engine`
- ElevenLabs successfully connected through ngrok to Phoenix.
- ngrok inspection showed:
  - request path `/ws/elevenlabs/speech-engine`
  - `User-Agent: ElevenLabs/1.0`
  - `X-Elevenlabs-Speech-Engine-Authorization: Bearer ...`
  - Phoenix response `101 Switching Protocols`
- A conversation token was successfully minted for the Speech Engine.
- A Node one-off script opened an ElevenLabs conversation WebSocket and received `conversation_initiation_metadata` plus ping events.
- The browser voice test was successfully used through ngrok:
  - Phoenix created a local `voice_session`.
  - ElevenLabs connected to the Phoenix Speech Engine WebSocket.
  - User speech produced `user_transcript` events.
  - Phoenix responded first with hardcoded `agent_response` messages, then with real LLM responses after OpenAI config was loaded.
  - ElevenLabs spoke those responses back.
- Example early hardcoded path:

```text
User: Hello. Does this work?
Phoenix: I heard you say: Hello. Does this work?

User: Who is the personality that you're talking to?
Phoenix: I heard you say: Who is the personality that you're talking to?
```

Example live LLM path with `gpt-5-nano · thinking minimal · 120 tokens`:

```text
User: Tell me a joke.
Abi: Sure thing! Here's a quick joke:

Why did the scarecrow win an award? Because he was outstanding in his field.

User: What is 78 times 90?
Abi: Nice and quick: 78 x 90 = 7,020.
```

Client-observed text response timing in that run was roughly 260-375ms from user transcript display to Abi text display. This is not a full end-to-end audio latency measure, but it is a useful indication that the Phoenix/Honcho/OpenAI leg is currently fast enough to continue with the non-streaming path.

## Immediate Next Plan

1. Decide the Honcho relationship/session memory model.
   - Likely model each app user as a Honcho peer.
   - Use Honcho sessions to connect a user peer and a person peer.
   - Use `GET /peers/{peer_id}/context?target={target_peer_id}` when inspecting one peer's view of another.
   - Store needed Honcho identifiers on users or voice sessions, not just on people.

2. Revisit the Honcho API flow before writing relationship data from voice.
   - Confirm exact session/message endpoints.
   - Confirm whether messages/conclusions should be written during author mode, test mode, or both.
   - Keep author mode and test mode separate:
     - Author mode updates Abi/master memory.
     - Test/user mode updates relationship/session memory.

3. Improve voice sessions.
   - The `voice_sessions` table and list screen exist and now show engine settings.
   - Next step is making detail pages useful for actual Speech Engine sessions and Honcho session IDs.
   - Later, link voice session detail pages to the memory inspection page.

4. Improve agent latency if needed.
   - The first agent loop is non-streaming.
   - Current `gpt-5-nano` plus `minimal` thinking feels quick in local/ngrok testing.
   - If turn latency regresses, implement chunked/streaming text back to ElevenLabs in the exact Speech Engine format.

5. Polish admin ergonomics.
   - Add clearer loading states around Honcho calls.
   - Add better empty/loading states around Speech Engine sessions.
   - Possibly add a direct "Open in Honcho" link if Honcho exposes a useful dashboard URL.

## Files Worth Reading First

- `lib/ear_flips/accounts/scope.ex`
- `lib/ear_flips/eleven_labs/client.ex`
- `lib/ear_flips/eleven_labs/speech_engine_auth.ex`
- `lib/ear_flips/catalog.ex`
- `lib/ear_flips/honcho/client.ex`
- `lib/ear_flips/open_ai/client.ex`
- `lib/ear_flips/speech/agent.ex`
- `lib/ear_flips/speech/engine_options.ex`
- `lib/ear_flips_web/live/admin_live/memory_index.ex`
- `lib/ear_flips_web/live/admin_live/person_show.ex`
- `lib/ear_flips_web/eleven_labs_speech_engine_socket.ex`
- `lib/ear_flips/voice.ex`
- `priv/repo/seeds.exs`
- `test/ear_flips/honcho/client_test.exs`
- `test/ear_flips_web/live/admin_live_test.exs`

## Known Gotchas

- `config/runtime.exs` reads env at server start. Changing `.env` is not enough; restart Phoenix after sourcing it.
- `HONCHO_BASE_URL` must include `/v3`.
- Do not print or commit real API keys/passwords from `.env`.
- The current Speech Engine loop / UUID checkpoint is committed as `2211380 Implement Phoenix speech engine loop`.
- IDs are UUID strings now. Do not assume numeric IDs in docs, tests, params, or UI examples.
- In local dev, `Connection that looks like TLS received on a clear channel` usually means something tried HTTPS/WSS against the plain HTTP Phoenix server. It is noisy but separate from the Speech Engine agent fallback path.
