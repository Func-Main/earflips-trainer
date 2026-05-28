defmodule EarFlipsWeb.ElevenLabsSpeechEngineSocketTest do
  use EarFlips.DataCase, async: false

  import EarFlips.AccountsFixtures
  import EarFlips.CatalogFixtures

  alias EarFlips.Voice
  alias EarFlipsWeb.ElevenLabsSpeechEngineSocket

  setup do
    original_honcho_config = Application.get_env(:ear_flips, EarFlips.Honcho)
    original_openai_config = Application.get_env(:ear_flips, EarFlips.OpenAI)
    original_memory_writer = Application.get_env(:ear_flips, :honcho_memory_writer)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.Honcho, original_honcho_config)
      Application.put_env(:ear_flips, EarFlips.OpenAI, original_openai_config)
      Application.put_env(:ear_flips, :honcho_memory_writer, original_memory_writer)
    end)
  end

  test "user_transcript returns Speech Engine agent_response frames" do
    {:ok, state} = ElevenLabsSpeechEngineSocket.init(%{})

    payload =
      Jason.encode!(%{
        type: "user_transcript",
        event_id: 42,
        user_transcript: [
          %{role: "agent", content: "Hi."},
          %{role: "user", content: "Can you hear me?"}
        ]
      })

    assert {:reply, :ok, [{:text, content_frame}, {:text, final_frame}], state} =
             ElevenLabsSpeechEngineSocket.handle_in({payload, [opcode: :text]}, state)

    assert Jason.decode!(content_frame) == %{
             "type" => "agent_response",
             "content" => "I heard you say: Can you hear me?",
             "event_id" => 42,
             "is_final" => false
           }

    assert Jason.decode!(final_frame) == %{
             "type" => "agent_response",
             "content" => "",
             "event_id" => 42,
             "is_final" => true
           }

    assert state.current_event_id == 42
  end

  test "user_transcript uses the speech agent when a voice session is bound" do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi", honcho_person_id: "abi"})
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")

    Application.put_env(:ear_flips, EarFlips.Honcho,
      api_key: nil,
      workspace_id: nil,
      base_url: nil
    )

    openai_generator = fn _model, messages, _opts ->
      [system_message, user_message] = messages

      assert system_message.content =~ "speaking as Abi"
      assert user_message.content =~ "Can you hear me?"

      {:ok, "Yes, I can hear you."}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: openai_generator
    )

    {:ok, state} = ElevenLabsSpeechEngineSocket.init(%{"voice_session_id" => voice_session.id})

    payload =
      Jason.encode!(%{
        type: "user_transcript",
        event_id: 42,
        user_transcript: [%{role: "user", content: "Can you hear me?"}]
      })

    assert {:reply, :ok, [{:text, content_frame}, {:text, _final_frame}], _state} =
             ElevenLabsSpeechEngineSocket.handle_in({payload, [opcode: :text]}, state)

    assert %{"content" => "Yes, I can hear you."} = Jason.decode!(content_frame)
  end

  test "user_transcript refreshes a voice session bound after socket init" do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi", honcho_person_id: "abi"})
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")
    {:ok, _voice_session} = Voice.bind_conversation(voice_session, "conv_late_bind")

    Application.put_env(:ear_flips, EarFlips.Honcho,
      api_key: nil,
      workspace_id: nil,
      base_url: nil
    )

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: fn _model, _messages, _opts -> {:ok, "Late binding worked."} end
    )

    {:ok, state} = ElevenLabsSpeechEngineSocket.init(%{})
    state = %{state | conversation_id: "conv_late_bind"}

    payload =
      Jason.encode!(%{
        type: "user_transcript",
        event_id: 42,
        user_transcript: [%{role: "user", content: "Can you hear me?"}]
      })

    assert {:reply, :ok, [{:text, content_frame}, {:text, _final_frame}], state} =
             ElevenLabsSpeechEngineSocket.handle_in({payload, [opcode: :text]}, state)

    assert state.voice_session.id == voice_session.id
    assert %{"content" => "Late binding worked."} = Jason.decode!(content_frame)
  end

  test "user_transcript writes user and Abi turns to Honcho relationship memory" do
    messages_agent = start_supervised!({Agent, fn -> [] end})

    user = user_fixture()
    {:ok, user} = EarFlips.Accounts.update_user_honcho_peer(user, "user_#{user.id}")
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi", honcho_person_id: "abi"})

    {:ok, voice_session} =
      Voice.create_voice_session(%{
        user_id: user.id,
        person_id: person.id,
        mode: "test",
        status: "active",
        honcho_session_id: "session-1",
        metadata: %{
          "honcho" => %{
            "memory" => %{
              "master_context" => %{"representation" => "Cached Abi memory."},
              "relationship_context" => %{"summary" => "Cached relationship memory."}
            }
          }
        },
        started_at: DateTime.utc_now()
      })

    Application.put_env(:ear_flips, :honcho_memory_writer, :sync)

    Application.put_env(:ear_flips, EarFlips.Honcho,
      api_key: "honcho-key",
      workspace_id: "workspace-1",
      base_url: "https://api.honcho.test/v3",
      req_options: [
        plug: fn conn ->
          case {conn.method, conn.request_path} do
            {"POST", "/v3/workspaces/workspace-1/sessions/session-1/messages"} ->
              Agent.update(messages_agent, &[Jason.decode!(Req.Test.raw_body(conn)) | &1])
              Req.Test.json(conn, %{"ok" => true})

            {method, path} ->
              flunk("unexpected Honcho #{method} #{path} during per-turn handling")
          end
        end
      ]
    )

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: fn _model, messages, _opts ->
        [system_message, user_message] = messages

        assert system_message.content =~ "Cached Abi memory."
        assert user_message.content =~ "Cached relationship memory."

        {:ok, "Yes, I can hear you."}
      end
    )

    {:ok, state} = ElevenLabsSpeechEngineSocket.init(%{"voice_session_id" => voice_session.id})

    payload =
      Jason.encode!(%{
        type: "user_transcript",
        event_id: 42,
        user_transcript: [%{role: "user", content: "Can you hear me?"}]
      })

    assert {:reply, :ok, [{:text, content_frame}, {:text, _final_frame}], _state} =
             ElevenLabsSpeechEngineSocket.handle_in({payload, [opcode: :text]}, state)

    assert %{"content" => "Yes, I can hear you."} = Jason.decode!(content_frame)
    user_peer_id = "user_#{user.id}"

    assert [
             %{"messages" => [%{"peer_id" => "abi", "content" => "Yes, I can hear you."}]},
             %{
               "messages" => [
                 %{"peer_id" => ^user_peer_id, "content" => "Can you hear me?"}
               ]
             }
           ] = Agent.get(messages_agent, & &1)
  end

  test "ping returns Speech Engine pong frame" do
    {:ok, state} = ElevenLabsSpeechEngineSocket.init(%{})
    payload = Jason.encode!(%{type: "ping"})

    assert {:reply, :ok, {:text, frame}, ^state} =
             ElevenLabsSpeechEngineSocket.handle_in({payload, [opcode: :text]}, state)

    assert Jason.decode!(frame) == %{"type" => "pong"}
  end

  test "init binds a pending voice session when voice_session_id is provided" do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope)
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")

    {:ok, state} =
      ElevenLabsSpeechEngineSocket.init(%{
        "voice_session_id" => voice_session.id
      })

    payload = Jason.encode!(%{type: "init", conversation_id: "conv_123"})

    assert {:ok, state} =
             ElevenLabsSpeechEngineSocket.handle_in({payload, [opcode: :text]}, state)

    assert state.conversation_id == "conv_123"
    assert state.voice_session.conversation_id == "conv_123"
    assert state.voice_session.status == "active"
  end
end
