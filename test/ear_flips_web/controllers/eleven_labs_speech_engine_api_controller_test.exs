defmodule EarFlipsWeb.ElevenLabsSpeechEngineApiControllerTest do
  use EarFlipsWeb.ConnCase, async: false

  import EarFlips.AccountsFixtures
  import EarFlips.CatalogFixtures

  alias EarFlips.Voice

  setup do
    original_config = Application.get_env(:ear_flips, EarFlips.ElevenLabs)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.ElevenLabs, original_config)
    end)
  end

  test "POST /elevenlabs/speech-engine/token creates a pending voice session", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)

    person =
      person_fixture(scope, %{
        voice_id: "PIGsltMj3gFMR34aFDI3",
        speech_engine_id: nil
      })

    plug = fn
      %{method: "GET", request_path: "/v1/speech-engine/seng_123"} = conn ->
        Req.Test.json(conn, %{
          "speech_engine" => %{"ws_url" => "wss://example.test/ws"},
          "tts" => %{"model_id" => "eleven_flash_v2"},
          "asr" => %{},
          "turn" => %{},
          "conversation" => %{},
          "privacy" => %{},
          "call_limits" => %{},
          "language" => "en",
          "overrides" => %{"first_message" => false}
        })

      %{method: "POST", request_path: "/v1/speech-engine"} = conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        payload = Jason.decode!(body)

        assert payload["tts"]["voice_id"] == "PIGsltMj3gFMR34aFDI3"

        Req.Test.json(conn, %{"speech_engine_id" => "seng_abi"})

      %{method: "GET", request_path: "/v1/convai/conversation/token"} = conn ->
        assert conn.query_params == %{"agent_id" => "seng_abi"}

        Req.Test.json(conn, %{"token" => "conversation-token"})
    end

    Application.put_env(:ear_flips, EarFlips.ElevenLabs,
      api_key: "eleven-key",
      speech_engine_id: "seng_123",
      base_url: "https://api.elevenlabs.test/v1",
      req_options: [plug: plug],
      internal_token: "internal-secret"
    )

    conn =
      conn
      |> log_in_user(user)
      |> post(~p"/elevenlabs/speech-engine/token", %{
        "person_id" => person.id,
        "mode" => "test",
        "openai_model" => "gpt-5-mini",
        "openai_reasoning_effort" => "low",
        "openai_max_tokens" => "160"
      })

    assert %{
             "conversation_token" => "conversation-token",
             "speech_engine_id" => "seng_abi",
             "voice_id" => "PIGsltMj3gFMR34aFDI3",
             "voice_session_id" => voice_session_id
           } = json_response(conn, 200)

    person = EarFlips.Catalog.get_person!(scope, person.id)
    assert person.speech_engine_id == "seng_abi"

    voice_session = Voice.get_voice_session!(voice_session_id)
    assert voice_session.user_id == user.id
    assert voice_session.person_id == person.id
    assert voice_session.mode == "test"
    assert voice_session.status == "pending"

    assert voice_session.metadata == %{
             "openai" => %{
               "model" => "gpt-5-mini",
               "reasoning_effort" => "low",
               "max_tokens" => 160
             },
             "elevenlabs" => %{
               "voice_id" => "PIGsltMj3gFMR34aFDI3",
               "speech_engine_id" => "seng_abi"
             }
           }
  end

  test "POST /elevenlabs/speech-engine/token rejects invalid engine options", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user))

    conn =
      conn
      |> log_in_user(user)
      |> post(~p"/elevenlabs/speech-engine/token", %{
        "person_id" => person.id,
        "mode" => "test",
        "openai_model" => "not-a-model"
      })

    assert json_response(conn, 400) == %{"error" => "invalid_model"}
    assert Voice.list_voice_sessions() == []
  end

  test "POST /elevenlabs/speech-engine/token allows author mode for authors", %{conn: conn} do
    owner = user_fixture()
    author = user_fixture()
    person = person_fixture(user_scope_fixture(owner))
    {:ok, _authorization} = EarFlips.Catalog.authorize_person(person, author.id, "author")

    plug = fn conn ->
      Req.Test.json(conn, %{"token" => "conversation-token"})
    end

    Application.put_env(:ear_flips, EarFlips.ElevenLabs,
      api_key: "eleven-key",
      speech_engine_id: "seng_123",
      base_url: "https://api.elevenlabs.test/v1",
      req_options: [plug: plug],
      internal_token: "internal-secret"
    )

    conn =
      conn
      |> log_in_user(author)
      |> post(~p"/elevenlabs/speech-engine/token", %{
        "person_id" => person.id,
        "mode" => "author"
      })

    %{"voice_session_id" => voice_session_id} = json_response(conn, 200)
    voice_session = Voice.get_voice_session!(voice_session_id)
    assert voice_session.user_id == author.id
    assert voice_session.person_id == person.id
    assert voice_session.mode == "author"
  end

  test "POST /elevenlabs/speech-engine/token allows guided training mode for authors", %{
    conn: conn
  } do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user))

    plug = fn conn ->
      Req.Test.json(conn, %{"token" => "conversation-token"})
    end

    Application.put_env(:ear_flips, EarFlips.ElevenLabs,
      api_key: "eleven-key",
      speech_engine_id: "seng_123",
      base_url: "https://api.elevenlabs.test/v1",
      req_options: [plug: plug],
      internal_token: "internal-secret"
    )

    conn =
      conn
      |> log_in_user(user)
      |> post(~p"/elevenlabs/speech-engine/token", %{
        "person_id" => person.id,
        "mode" => "guided_training",
        "pack_slug" => "values_and_social_views",
        "card_id" => "views_on_homosexuality",
        "prompt_text" => "What are your views on homosexuality?",
        "honcho_session_id" => "ear_flips_guided_training_user_person_pack"
      })

    %{"voice_session_id" => voice_session_id} = json_response(conn, 200)
    voice_session = Voice.get_voice_session!(voice_session_id)
    assert voice_session.mode == "guided_training"

    assert voice_session.metadata["training"] == %{
             "pack_slug" => "values_and_social_views",
             "card_id" => "views_on_homosexuality",
             "prompt_text" => "What are your views on homosexuality?",
             "honcho_session_id" => "ear_flips_guided_training_user_person_pack"
           }
  end

  test "POST /elevenlabs/speech-engine/token rejects author mode for testers", %{conn: conn} do
    owner = user_fixture()
    tester = user_fixture()
    person = person_fixture(user_scope_fixture(owner))
    {:ok, _authorization} = EarFlips.Catalog.authorize_person(person, tester.id, "tester")

    conn =
      conn
      |> log_in_user(tester)
      |> post(~p"/elevenlabs/speech-engine/token", %{
        "person_id" => person.id,
        "mode" => "author"
      })

    assert json_response(conn, 403) == %{"error" => "forbidden"}
    assert Voice.list_voice_sessions() == []
  end

  test "POST /elevenlabs/speech-engine/token rejects invalid modes", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user))

    conn =
      conn
      |> log_in_user(user)
      |> post(~p"/elevenlabs/speech-engine/token", %{
        "person_id" => person.id,
        "mode" => "owner"
      })

    assert json_response(conn, 400) == %{"error" => "invalid_mode"}
    assert Voice.list_voice_sessions() == []
  end

  test "POST /elevenlabs/speech-engine/bind binds a scoped browser voice session", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope)
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")

    conn =
      conn
      |> log_in_user(user)
      |> post(~p"/elevenlabs/speech-engine/bind", %{
        "voice_session_id" => voice_session.id,
        "conversation_id" => "conv_browser_123"
      })

    assert json_response(conn, 200) == %{
             "status" => "ok",
             "voice_session_id" => voice_session.id,
             "conversation_id" => "conv_browser_123"
           }

    voice_session = Voice.get_voice_session!(voice_session.id)
    assert voice_session.conversation_id == "conv_browser_123"
    assert voice_session.status == "active"
  end

  test "POST /elevenlabs/speech-engine/bind rejects another user's voice session", %{conn: conn} do
    owner = user_fixture()
    other_user = user_fixture()
    scope = user_scope_fixture(owner)
    person = person_fixture(scope)
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")

    conn =
      conn
      |> log_in_user(other_user)
      |> post(~p"/elevenlabs/speech-engine/bind", %{
        "voice_session_id" => voice_session.id,
        "conversation_id" => "conv_browser_123"
      })

    assert json_response(conn, 404) == %{"error" => "voice_session_not_found"}

    voice_session = Voice.get_voice_session!(voice_session.id)
    assert is_nil(voice_session.conversation_id)
    assert voice_session.status == "pending"
  end

  test "POST /internal/elevenlabs/speech-engine/turn requires the internal token", %{conn: conn} do
    Application.put_env(:ear_flips, EarFlips.ElevenLabs, internal_token: "internal-secret")

    conn =
      post(conn, ~p"/internal/elevenlabs/speech-engine/turn", %{
        "transcript" => [%{"role" => "user", "content" => "hello"}]
      })

    assert json_response(conn, 401) == %{"error" => "unauthorized"}
  end

  test "POST /internal/elevenlabs/speech-engine/turn returns a speakable text response", %{
    conn: conn
  } do
    Application.put_env(:ear_flips, EarFlips.ElevenLabs, internal_token: "internal-secret")

    conn =
      conn
      |> put_req_header("authorization", "Bearer internal-secret")
      |> post(~p"/internal/elevenlabs/speech-engine/turn", %{
        "transcript" => [
          %{"role" => "agent", "content" => "Hi."},
          %{"role" => "user", "content" => "Can you hear me?"}
        ]
      })

    assert text_response(conn, 200) == "I heard you say: Can you hear me?"
  end

  test "POST /internal/elevenlabs/speech-engine/init binds a voice session to a conversation", %{
    conn: conn
  } do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope)
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")

    Application.put_env(:ear_flips, EarFlips.ElevenLabs, internal_token: "internal-secret")

    conn =
      conn
      |> put_req_header("authorization", "Bearer internal-secret")
      |> post(~p"/internal/elevenlabs/speech-engine/init", %{
        "voice_session_id" => voice_session.id,
        "conversation_id" => "conv_123"
      })

    assert json_response(conn, 200) == %{
             "status" => "ok",
             "voice_session_id" => voice_session.id
           }

    voice_session = Voice.get_voice_session!(voice_session.id)
    assert voice_session.conversation_id == "conv_123"
    assert voice_session.status == "active"
  end

  test "POST /internal/elevenlabs/speech-engine/close ends a bound voice session", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope)
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")
    {:ok, voice_session} = Voice.bind_conversation(voice_session, "conv_123")

    Application.put_env(:ear_flips, EarFlips.ElevenLabs, internal_token: "internal-secret")

    conn =
      conn
      |> put_req_header("authorization", "Bearer internal-secret")
      |> post(~p"/internal/elevenlabs/speech-engine/close", %{
        "conversation_id" => "conv_123",
        "transcript" => [%{"role" => "user", "content" => "bye"}]
      })

    assert json_response(conn, 200) == %{"status" => "ok"}

    voice_session = Voice.get_voice_session!(voice_session.id)
    assert voice_session.status == "ended"
    assert voice_session.transcript == %{"events" => [%{"role" => "user", "content" => "bye"}]}
  end
end
