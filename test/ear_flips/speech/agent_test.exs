defmodule EarFlips.Speech.AgentTest do
  use EarFlips.DataCase, async: false

  import EarFlips.AccountsFixtures
  import EarFlips.CatalogFixtures

  alias EarFlips.Speech.Agent
  alias EarFlips.Voice

  setup do
    original_honcho_config = Application.get_env(:ear_flips, EarFlips.Honcho)
    original_openai_config = Application.get_env(:ear_flips, EarFlips.OpenAI)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.Honcho, original_honcho_config)
      Application.put_env(:ear_flips, EarFlips.OpenAI, original_openai_config)
    end)
  end

  test "reply/2 uses person profile, Honcho memory, and mode in the OpenAI prompt" do
    user = user_fixture()
    scope = user_scope_fixture(user)

    person =
      person_fixture(scope, %{
        name: "Abi",
        role: "seed_person",
        bio: "Warm, direct, and practical.",
        presence: """
        ## Voice
        Abi answers direct questions plainly, warmly, and without corporate hedging.
        """,
        honcho_person_id: "abi"
      })

    honcho_plug = fn conn ->
      assert conn.method == "GET"
      assert conn.request_path =~ "/workspaces/workspace-1/peers/abi/context"

      Req.Test.json(conn, %{
        "peer_card" => ["Tone: Warm and direct", "Boundary: Do not claim memory was saved"],
        "representation" => "Abi helps authors shape an AI personality."
      })
    end

    Application.put_env(:ear_flips, EarFlips.Honcho,
      api_key: "honcho-key",
      workspace_id: "workspace-1",
      base_url: "https://api.honcho.test/v3",
      req_options: [plug: honcho_plug]
    )

    {:ok, voice_session} =
      Voice.start_voice_session(scope, person, "author", %{
        "openai" => %{
          "model" => "gpt-5-mini",
          "reasoning_effort" => "low",
          "max_tokens" => 160
        }
      })

    openai_generator = fn model, messages, opts ->
      [system_message, user_message] = messages

      assert model == "openai:gpt-5-mini"
      assert opts[:max_tokens] == 160
      assert opts[:reasoning_effort] == :low
      assert system_message.content =~ "authorized author"
      assert system_message.content =~ "Do not claim that memory has been saved"
      assert system_message.content =~ "Canonical presence profile for Abi"
      assert system_message.content =~ "without corporate hedging"
      assert user_message.content =~ "Conversation mode: author"
      assert user_message.content =~ "Name: Abi"
      assert user_message.content =~ "Warm, direct, and practical."
      assert user_message.content =~ "Canonical presence profile:"
      assert user_message.content =~ "Abi answers direct questions plainly"
      assert user_message.content =~ "Tone: Warm and direct"
      assert user_message.content =~ "How should Abi respond to uncertainty?"

      {:ok, "Abi should ask a grounded follow-up."}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: openai_generator
    )

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "How should Abi respond to uncertainty?"}
           ]) == "Abi should ask a grounded follow-up."
  end

  test "reply/2 falls back to the debug response when OpenAI is not configured" do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi"})
    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")

    Application.put_env(:ear_flips, EarFlips.Honcho, api_key: nil)
    Application.put_env(:ear_flips, EarFlips.OpenAI, api_key: nil, model: nil)

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "Can you hear me?"}
           ]) == "I heard you say: Can you hear me?"
  end

  test "reply/2 tells test mode to follow the latest user topic over prior context" do
    user = user_fixture()
    scope = user_scope_fixture(user)

    person =
      person_fixture(scope, %{
        name: "Abi",
        role: "seed_person",
        bio: "Warm, direct, and practical."
      })

    {:ok, voice_session} =
      Voice.start_voice_session(scope, person, "test", %{
        "honcho" => %{
          "memory" => %{
            "master_context" => %{"peer_card" => ["Tone: Warm and direct"]},
            "relationship_context" => %{
              "messages" => [
                %{"peer_id" => person.honcho_person_id, "content" => "Let's do a meditation."}
              ]
            }
          }
        }
      })

    openai_generator = fn _model, messages, _opts ->
      [system_message, user_message] = messages

      assert system_message.content =~ "latest user turn changes topic"
      assert system_message.content =~ "do not steer back to the previous topic"
      assert user_message.content =~ "Answer the latest user turn directly first"
      assert user_message.content =~ "Where should I eat in Crouch End?"

      {:ok, "For Crouch End, I’d start with a couple of nearby options."}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: openai_generator
    )

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "Can we meditate?"},
             %{"role" => "agent", "content" => "Sure, let's breathe."},
             %{"role" => "user", "content" => "Where should I eat in Crouch End?"}
           ]) == "For Crouch End, I’d start with a couple of nearby options."
  end

  test "reply/2 tells test mode not to smooth or invent the person's voice" do
    user = user_fixture()
    scope = user_scope_fixture(user)

    person =
      person_fixture(scope, %{
        name: "Dan",
        role: "seed_person",
        bio: "Direct and independent.",
        presence: """
        ## Conversational Style
        Dan is brief, direct, and conversational. He often answers the core question without much setup.

        ## Voice Patterns
        Common openers: "I think...", "I really like...", "Well..."
        Compact summaries: "Great music, great actors."

        ## Boundaries And Rejected Patterns
        Avoid sounding overly polished, poetic, therapeutic, or motivational.
        Do not invent biographical tastes from sparse context.
        """
      })

    {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")

    openai_generator = fn _model, messages, _opts ->
      [system_message, user_message] = messages

      assert system_message.content =~ "documented cadence first"
      assert system_message.content =~ "Do not smooth, poeticize, professionalize"
      assert system_message.content =~ "Do not invent autobiographical tastes"
      assert system_message.content =~ "Ask a clarifying question only when needed"
      assert user_message.content =~ "Dan is brief, direct, and conversational"
      assert user_message.content =~ "The film."

      {:ok, "Oh, the film. I meant Gladiator, unless you mean one from this year."}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: openai_generator
    )

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "One of your favourite films this year."},
             %{
               "role" => "agent",
               "content" => "I’m not sure this year, actually. I really like Gladiator though."
             },
             %{"role" => "user", "content" => "The film."}
           ]) == "Oh, the film. I meant Gladiator, unless you mean one from this year."
  end

  test "reply/2 constrains guided training to card reading and brief acknowledgements" do
    user = user_fixture()
    scope = user_scope_fixture(user)

    person =
      person_fixture(scope, %{
        name: "Dan",
        role: "training_sandbox",
        bio: "Training sandbox."
      })

    {:ok, voice_session} =
      Voice.start_voice_session(scope, person, "guided_training", %{
        "training" => %{
          "pack_slug" => "values_and_social_views",
          "card_id" => "views_on_homosexuality",
          "prompt_text" => "What are your views on homosexuality?"
        }
      })

    openai_generator = fn _model, messages, _opts ->
      [system_message, user_message] = messages

      assert system_message.content =~ "voice guide for a structured personality training pack"
      assert system_message.content =~ "Do not answer the card yourself"
      assert system_message.content =~ "Vary it slightly"
      assert user_message.content =~ "Conversation mode: guided_training"
      assert user_message.content =~ "views_on_homosexuality"
      assert user_message.content =~ "I love it."

      {:ok, "Captured. Use Accept, Redo, or Skip."}
    end

    Application.put_env(
      :ear_flips,
      EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: openai_generator
    )

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "I love it."}
           ]) == "Captured. Use Accept, Redo, or Skip."

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "People are people."}
           ]) == "Noted. Use Accept, Redo, or Skip."
  end

  test "reply/2 continues from and persists OpenAI response state" do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi"})

    {:ok, voice_session} =
      Voice.start_voice_session(scope, person, "test", %{
        "openai" => %{"previous_response_id" => "resp_previous"},
        "honcho" => %{"memory" => %{"master_context" => %{"peer_card" => ["Tone: Warm"]}}}
      })

    openai_generator = fn _model, messages, opts ->
      [_system_message, user_message] = messages

      assert opts[:provider_options][:previous_response_id] == "resp_previous"

      assert user_message.content =~
               "Previous turns are available through the Responses API state"

      refute user_message.content =~ "Recent transcript:"
      assert user_message.content =~ "What's a good place to eat in Crouch End?"

      {:ok, response("Try Bistro Aix for a classic local dinner.", "resp_next")}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: openai_generator
    )

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "What's a good place to eat in Crouch End?"}
           ]) == "Try Bistro Aix for a classic local dinner."

    voice_session = Voice.get_voice_session!(voice_session.id)
    assert voice_session.metadata["openai"]["previous_response_id"] == "resp_next"
  end

  test "reply/2 continues once when OpenAI stops because of output length" do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi"})

    {:ok, voice_session} =
      Voice.start_voice_session(scope, person, "test", %{
        "honcho" => %{"memory" => %{"master_context" => %{"peer_card" => ["Tone: Warm"]}}}
      })

    {:ok, calls} = Elixir.Agent.start_link(fn -> 0 end)

    openai_generator = fn _model, messages, opts ->
      call = Elixir.Agent.get_and_update(calls, &{&1, &1 + 1})

      if call == 0 do
        refute Keyword.has_key?(opts, :provider_options)
        {:ok, response("It really comes alive at", "resp_cut", :length)}
      else
        [_system_message, user_message] = messages

        assert opts[:provider_options][:previous_response_id] == "resp_cut"
        assert user_message.content =~ "Continue the previous answer"

        {:ok, response("night, especially around the main bars.", "resp_done", :stop)}
      end
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      generator: openai_generator
    )

    assert Agent.reply(voice_session, [
             %{"role" => "user", "content" => "Tell me about La Nogalera."}
           ]) == "It really comes alive at night, especially around the main bars."

    voice_session = Voice.get_voice_session!(voice_session.id)
    assert voice_session.metadata["openai"]["previous_response_id"] == "resp_done"
    assert voice_session.metadata["openai"]["finish_reason"] == "stop"
  end

  defp response(text, id, finish_reason \\ nil) do
    %ReqLLM.Response{
      id: id,
      model: "gpt-5-nano",
      context: ReqLLM.Context.new(),
      message: ReqLLM.Context.assistant(text),
      finish_reason: finish_reason
    }
  end
end
