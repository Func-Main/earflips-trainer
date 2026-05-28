# Honcho Relationship Memory Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Persist test-mode voice conversations into Honcho relationship/session memory without blocking the live voice loop.

**Architecture:** Keep `Person.honcho_person_id` as Abi's stable master peer and add `User.honcho_peer_id` for the app user peer. Test-mode voice sessions create/get a Honcho session containing both peers, then enqueue supervised async writes for each user and Abi turn. Author mode remains read-only for relationship memory.

**Tech Stack:** Phoenix 1.8, Ecto/Postgres, Req, Honcho v3 API, `Task.Supervisor`.

---

### Task 1: Honcho Client Session API

**Files:**
- Modify: `lib/ear_flips/honcho/client.ex`
- Test: `test/ear_flips/honcho/client_test.exs`

- [ ] Add tests for `get_or_create_session/3`, `add_session_peers/4`, `add_session_messages/3`, and `get_session_context/3`.
- [ ] Implement URL builders and Req calls for Honcho v3 session endpoints.
- [ ] Run `mix test test/ear_flips/honcho/client_test.exs`.

### Task 2: User Honcho Identity And Session Bootstrap

**Files:**
- Create: `priv/repo/migrations/*_add_honcho_peer_id_to_users.exs`
- Modify: `lib/ear_flips/accounts/user.ex`
- Modify: `lib/ear_flips/accounts.ex`
- Create: `lib/ear_flips/honcho/memory.ex`
- Modify: `lib/ear_flips/voice.ex`
- Test: `test/ear_flips/accounts_test.exs`
- Test: `test/ear_flips/voice_test.exs`

- [ ] Add `users.honcho_peer_id` with a unique index.
- [ ] Add a user changeset/context function that stores Honcho peer IDs without touching auth flows.
- [ ] Add `EarFlips.Honcho.Memory.prepare_voice_session/3` for test-mode setup and author-mode no-op.
- [ ] Call the preparation function from `Voice.start_voice_session/4`.
- [ ] Run `mix test test/ear_flips/accounts_test.exs test/ear_flips/voice_test.exs`.

### Task 3: Async Turn Writes

**Files:**
- Modify: `lib/ear_flips/application.ex`
- Modify: `lib/ear_flips/honcho/memory.ex`
- Modify: `lib/ear_flips_web/eleven_labs_speech_engine_socket.ex`
- Test: `test/ear_flips_web/eleven_labs_speech_engine_socket_test.exs`

- [ ] Add `Task.Supervisor` to the application supervision tree.
- [ ] Add `enqueue_turn_write/3` and synchronous helper functions that write user/assistant turns by peer ID.
- [ ] Update the socket to enqueue the latest user turn before generation and Abi's response after generation.
- [ ] Run `mix test test/ear_flips_web/eleven_labs_speech_engine_socket_test.exs`.

### Task 4: Inspection UI

**Files:**
- Modify: `lib/ear_flips_web/live/admin_live/memory_index.ex`
- Modify: `lib/ear_flips_web/live/admin_live/voice_session_index.ex`
- Test: `test/ear_flips_web/live/admin_live_test.exs`

- [ ] Show the current user's Honcho peer and relationship context status on `/memory`.
- [ ] Show compact Honcho session ID on `/voice-sessions`.
- [ ] Keep routes in the existing authenticated `live_session :require_authenticated_user`.
- [ ] Run relevant LiveView tests.

### Task 5: Full Verification

- [ ] Run `mix format`.
- [ ] Run `mix precommit`.
- [ ] Fix any compile, format, or test failures.
