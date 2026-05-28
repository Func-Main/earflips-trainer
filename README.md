# EarFlips

Phoenix backend for the EarFlips personality authoring MVP.

This app follows the Phoenix/Fly architecture direction from
`remote/docs/architecture-reconsideration-phoenix.md`:

* Phoenix 1.8 app, LiveView admin surface, Ecto/Postgres data layer.
* `phx.gen.auth` email/password authentication.
* App-owned `people`, `person_authorizations`, and `voice_sessions` tables.
* Raw ElevenLabs Speech Engine WebSocket endpoint at `/ws/elevenlabs/speech-engine`.
* External service configuration for OpenAI, Honcho, and ElevenLabs via environment variables.

To start your Phoenix server:

* Run `mix setup` to install and setup dependencies
* Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`

Now you can visit [`localhost:4000`](http://localhost:4000) from your browser.

Ready to run in production? Please [check our deployment guides](https://hexdocs.pm/phoenix/deployment.html).

## Learn more

* Official website: https://www.phoenixframework.org/
* Guides: https://hexdocs.pm/phoenix/overview.html
* Docs: https://hexdocs.pm/phoenix
* Forum: https://elixirforum.com/c/phoenix-forum
* Source: https://github.com/phoenixframework/phoenix
