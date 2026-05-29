# EarFlips

Phoenix backend for the EarFlips personality authoring MVP.

## Watch the Demo Video

> [Watch the EarFlips personality training demo video](https://www.dropbox.com/scl/fi/j9zy9xhv05l578nzrrc7a/demo-2.mp4?rlkey=g9qsggs1onmtfou9ln9w0yvkv&st=o9rw0iwa&dl=0)
>
> This demo covers personality configuration, training cards, Presence
> generation, and user testing. Use the written steps below for `.env` setup and
> super admin login.

## Super Admin Workflow

Follow these steps to log in as a super admin, configure a personality, train it,
build its Presence profile, and test it as a user.

### 1. Set up `.env`

Create or update `.env` in the project root with the keys needed for login,
training, Presence generation, Honcho memory, and ElevenLabs voice sessions:

```sh
export OPENAI_API_KEY="..."

export HONCHO_API_KEY="..."
export HONCHO_WORKSPACE_ID="..."
export HONCHO_BASE_URL="https://api.honcho.dev/v3"

export ELEVENLABS_API_KEY="..."
export ELEVENLABS_BASE_URL="https://api.elevenlabs.io/v1"

export SEED_SUPER_ADMIN_EMAIL="admin@example.com"
export SEED_SUPER_ADMIN_PASSWORD="change-me"

export SEED_ABI_HONCHO_PERSON_ID="..."
export SEED_ABI_VOICE_ID="..."
```

Load it into the shell before running setup or starting Phoenix:

```sh
source .env
```

Do not commit real API keys or passwords.

### 2. Start the app

```sh
mix setup
mix phx.server
```

Open [`localhost:4000`](http://localhost:4000).

### 3. Log in as a super admin

1. Go to [`localhost:4000/users/log-in`](http://localhost:4000/users/log-in).
2. Log in with the seeded super admin email and password:
   - `SEED_SUPER_ADMIN_EMAIL`
   - `SEED_SUPER_ADMIN_PASSWORD`
3. After login, you should land on `/people`.

If there is no super admin account yet, set `SEED_SUPER_ADMIN_EMAIL` and
`SEED_SUPER_ADMIN_PASSWORD`, then run:

```sh
mix run priv/repo/seeds.exs
```

### 4. Configure the personality details

1. Open `/people`.
2. Create a new person with `/people/new`, or open an existing person and click
   `Edit`.
3. Set the important fields:
   - `Name`: the personality display name.
   - `Slug`: the URL-safe identifier used by training routes.
   - `Role`: an internal label, such as `training_sandbox`.
   - `Honcho person ID`: the Honcho peer/person identifier used for memory.
   - `ElevenLabs voice ID`: the voice used in browser voice sessions.
   - `ElevenLabs Speech Engine ID`: the Speech Engine resource for this person.
   - `Bio`: short background for humans reviewing the record.
   - `Presence`: leave blank for a new personality, or paste existing canonical
     Presence Markdown.
   - `Active`: checked.
4. Click `Save person`.

### 5. Train the personality with cards

1. From `/people`, open the personality.
2. Click `Train <name>`, or go to `/people/:slug/train`.
3. Pick a training collection. For Presence building, use:
   - `Presence: The Big Five`
   - `Presence: Communication Style`
   - `Presence: Values and Social Views`
4. Use the queue filter:
   - `unanswered`: cards still needing answers.
   - `needs_retry`: answers saved locally but not synced to Honcho.
   - `all`: every card in the selected collection/category.
5. For each card, answer naturally in the `Transcript` box, or click
   `Start voice` and answer aloud.
6. Review the transcript.
7. Click `Accept` to save the answer and queue Honcho sync.
8. Use `Redo` to clear a bad transcript, or `Skip` if the card should not count.
9. Repeat until the key Presence packs have enough accepted answers.

### 6. Build and apply `presence.md`

1. Return to the person detail page, `/people/:id`.
2. In the `Profile` section, click `Craft Presence`.
3. Wait for the OpenAI-backed draft.
4. Review and edit the `Draft Presence` textarea.
5. Click `Apply Presence`.

The applied Presence is stored on the person record and is the Markdown content
that would become `presence.md`.

### 7. Test the new personality as a user

1. From the person detail page, click `Test user conversation`.
2. Or go directly to `/voice-sessions/test?person_id=<person-id>&mode=test`.
3. Choose the model, thinking budget, and token limit.
4. Click `Start` and allow microphone access.
5. Talk to the personality like a normal user.
6. Click `End`.
7. Open `/voice-sessions` to review the session history.

Use `mode=test` for user-like testing. `mode=author` is for authoring and
training conversations and is only available to super admins, owners, or authors
for the selected person.

## Project Overview

This app follows the Phoenix/Fly architecture direction from
`remote/docs/architecture-reconsideration-phoenix.md`:

- Phoenix 1.8 app, LiveView admin surface, Ecto/Postgres data layer.
- `phx.gen.auth` email/password authentication.
- App-owned `people`, `person_authorizations`, and `voice_sessions` tables.
- Raw ElevenLabs Speech Engine WebSocket endpoint at `/ws/elevenlabs/speech-engine`.
- External service configuration for OpenAI, Honcho, and ElevenLabs via environment variables.

## Local setup

Install dependencies, create the database, run migrations, and seed default content:

```sh
mix setup
```

Start Phoenix:

```sh
mix phx.server
```

Or start it inside IEx:

```sh
iex -S mix phx.server
```

Then visit [`localhost:4000`](http://localhost:4000).

## Environment

Runtime configuration is read from environment variables when Phoenix starts. If
you change `.env`, source it again and restart the server.

Core service variables:

```sh
export OPENAI_API_KEY="..."
export OPENAI_MODEL="gpt-5-nano"
export OPENAI_REASONING_EFFORT="minimal"
export OPENAI_MAX_TOKENS="320"

export HONCHO_API_KEY="..."
export HONCHO_WORKSPACE_ID="..."
export HONCHO_BASE_URL="https://api.honcho.dev/v3"

export ELEVENLABS_API_KEY="..."
export ELEVENLABS_SPEECH_ENGINE_ID="..."
export SPEECH_ENGINE_INTERNAL_TOKEN="..."
```

Seed variables:

```sh
export SEED_SUPER_ADMIN_EMAIL="admin@example.com"
export SEED_SUPER_ADMIN_PASSWORD="change-me"

export SEED_ABI_NAME="Abi"
export SEED_ABI_SLUG="abi"
export SEED_ABI_HONCHO_PERSON_ID="..."
export SEED_ABI_VOICE_ID="..."

export SEED_DAN_NAME="Dan"
export SEED_DAN_SLUG="dan"
export SEED_DAN_HONCHO_PERSON_ID="ear_flips_person_dan"
export SEED_DAN_VOICE_ID="..."
export SEED_DAN_SPEECH_ENGINE_ID="..."
```

Run seeds after setting seed variables:

```sh
mix run priv/repo/seeds.exs
```

The super admin seed upserts a confirmed user with role `super_admin`. Super
admins do not need `person_authorizations` rows; access comes from the auth
scope and they can see, edit, train, and test every person.

## Super Admin Login

1. Start the server and go to [`localhost:4000/users/log-in`](http://localhost:4000/users/log-in).
2. Log in with `SEED_SUPER_ADMIN_EMAIL` and `SEED_SUPER_ADMIN_PASSWORD`.
3. After login, the app redirects to `/people`.

The admin LiveViews are intentionally inside the authenticated router scope:

- `scope "/", EarFlipsWeb`
- `pipe_through [:browser, :require_authenticated_user]`
- `live_session :require_authenticated_user`

That scope is required because these pages need `@current_scope` for person
access, training writes, Honcho sync, voice-session creation, and Presence
updates.

## Configure a Personality

Open `/people`, then create or edit a person.

Set these person details:

- `Name`: display name for the personality.
- `Slug`: stable URL slug, used by training routes such as `/people/:slug/train`.
- `Role`: internal label such as `seed_person` or `training_sandbox`.
- `Honcho person ID`: the Honcho peer/person identifier used for memory.
- `ElevenLabs voice ID`: the voice used when the browser starts a voice session.
- `ElevenLabs Speech Engine ID`: the Speech Engine resource for this person.
- `Bio`: short human-readable background.
- `Presence`: canonical Markdown profile used by the speech agent.
- `Active`: whether the person should be available in admin flows.

Save the person before training or testing. If you change environment variables,
restart Phoenix before starting a voice session.

## Train with Cards

1. Open `/people` and select the person.
2. Click `Train <name>`, or go directly to `/people/:slug/train`.
3. Pick a training collection at the top of the training page.
4. Use the category and queue filters in the prompt playlist:
   - `unanswered`: only prompts without a saved answer.
   - `needs_retry`: answers saved locally but not synced to Honcho.
   - `all`: every prompt in the selected collection/category.
5. For each card, answer naturally in the `Transcript` box or click `Start voice`
   and let the ElevenLabs browser session capture the answer.
6. Review the transcript.
7. Click `Accept` to save the answer locally and queue Honcho sync.
8. Use `Redo` to clear the current transcript, or `Skip` to record a skipped card.
9. If a card shows pending or failed Honcho sync, switch the queue to `needs_retry`
   and click `Retry` after fixing service configuration.

The Presence-specific training collections are:

- `Presence: The Big Five`
- `Presence: Communication Style`
- `Presence: Values and Social Views`

The `Master Pack` is also available for broader personality and style training.

## Build `presence.md`

The app stores the canonical Presence profile in the person `presence` field.
To produce the Markdown that would become `presence.md`:

1. Finish enough Presence training cards for the personality.
2. Return to `/people/:id`.
3. In the `Profile` section, click `Craft Presence`.
4. Wait for the OpenAI-backed draft to appear.
5. Read and edit the `Draft Presence` textarea.
6. Click `Apply Presence`.

The generated profile follows this structure:

```md
# Presence
## Essence
## Personality
## Values And Worldview
## Conversational Style
## Voice Patterns
## Boundaries And Rejected Patterns
## Canonical Examples
```

`Craft Presence` uses the latest non-skipped guided training answers from the
Presence packs and the existing person profile. If it says there are no training
answers, complete and accept more Presence cards first. If it says OpenAI is not
configured, set `OPENAI_API_KEY` and restart Phoenix.

## Test as a User

1. Open the person detail page from `/people`.
2. Click `Test user conversation`, or go to `/voice-sessions/test?person_id=<person-id>&mode=test`.
3. Choose the model, thinking budget, and token limit for the session.
4. Click `Start` and allow microphone access in the browser.
5. Talk to the personality as a normal end user.
6. Click `End` when finished.
7. Open `/voice-sessions` to review session history and audit metadata.

Use `mode=test` for user-like conversations. `mode=author` is for authoring and
training conversations and is only available to super admins, owners, or authors
for the selected person.

## Useful Routes

- `/people`: list personalities visible to the current scope.
- `/people/new`: create a person.
- `/people/:id`: inspect a person, craft Presence, manage access, launch training or testing.
- `/people/:id/edit`: edit person details.
- `/people/:slug/train`: guided training cards.
- `/training-content`: inspect available training packs.
- `/memory?person_id=:id`: inspect Honcho memory for a person.
- `/voice-sessions/test`: start an ElevenLabs Speech Engine test session.
- `/voice-sessions`: review voice-session history.

## Verification

Before handing off code changes, run:

```sh
mix precommit
```

Ready to run in production? Please [check the Phoenix deployment guides](https://hexdocs.pm/phoenix/deployment.html).

## Learn more

- Official website: https://www.phoenixframework.org/
- Guides: https://hexdocs.pm/phoenix/overview.html
- Docs: https://hexdocs.pm/phoenix
- Forum: https://elixirforum.com/c/phoenix-forum
- Source: https://github.com/phoenixframework/phoenix
