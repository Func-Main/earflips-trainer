# Speech Engine End-to-End Spike

Last updated: 2026-05-26

## Purpose

Prove the runtime path before building Abi's real voice brain:

```text
React UI -> Phoenix token endpoint -> ElevenLabs Speech Engine -> Phoenix WebSocket -> ElevenLabs speech
```

This spike intentionally uses a hardcoded Phoenix response. It should answer whether the ElevenLabs client session, server callback, response frames, interruption, and local voice-session correlation can work together without a Node adapter.

## Pieces Added

- Phoenix token endpoint:
  - `POST /elevenlabs/speech-engine/token`
  - Authenticated browser route inside the existing `:require_authenticated_user` controller scope.
  - Creates a pending `voice_sessions` row for the selected person and returns an ElevenLabs conversation token.

- Phoenix Speech Engine WebSocket:
  - `GET /ws/elevenlabs/speech-engine`
  - Verifies the `X-Elevenlabs-Speech-Engine-Authorization` JWT header using the documented HS256 scheme.
  - Handles incoming `init`, `user_transcript`, `ping`, `close`, and `error` messages.
  - Sends outgoing `agent_response` and `pong` messages.

- Phoenix internal fallback endpoints:
  - `POST /internal/elevenlabs/speech-engine/init`
  - `POST /internal/elevenlabs/speech-engine/turn`
  - `POST /internal/elevenlabs/speech-engine/close`
  - These use the `:api` pipeline and require `Authorization: Bearer $SPEECH_ENGINE_INTERNAL_TOKEN`.
  - They are retained as a test/fallback seam, but the preferred backend path is the raw Phoenix WebSocket.

## Environment

```sh
export ELEVENLABS_API_KEY=
export ELEVENLABS_SPEECH_ENGINE_ID=
export ELEVENLABS_BASE_URL=https://api.elevenlabs.io/v1
export ELEVENLABS_SERVER_WS_URL=ws://localhost:4000/ws/elevenlabs/speech-engine
export SPEECH_ENGINE_INTERNAL_TOKEN=
```

## Local Run

1. Start Phoenix:

```sh
set -a && source .env && set +a && mix phx.server
```

2. Configure the ElevenLabs Speech Engine resource WebSocket URL to the public tunnel for Phoenix:

```text
wss://<tunnel-host>/ws/elevenlabs/speech-engine
```

3. From the React UI, request `POST /elevenlabs/speech-engine/token` with:

```json
{
  "person_id": "<person-uuid>",
  "mode": "test"
}
```

Then call `conversation.startSession({ conversationToken })`.

## Success Criteria

- React can start a Speech Engine session with the Phoenix-issued token.
- ElevenLabs connects to the Phoenix WebSocket.
- Phoenix accepts a valid ElevenLabs Speech Engine JWT header.
- Phoenix receives `init` and `user_transcript`.
- Phoenix sends `agent_response` frames with the received `event_id`.
- ElevenLabs speaks the hardcoded response from Phoenix.
- Speaking over the response produces a new transcript event and does not leave the Phoenix socket wedged.
- We know whether automatic `voice_session_id` correlation is available via ElevenLabs session metadata/upstream URL, or needs a different binding design.

## Current Known Gap

Automatic voice-session correlation is not proven. The socket can bind a local row if `voice_session_id` is provided as a WebSocket query param, but we still need to confirm whether the React/ElevenLabs flow can actually carry that value to the upstream Speech Engine server.
