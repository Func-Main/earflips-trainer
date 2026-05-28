defmodule EarFlipsWeb.AdminLiveTest do
  use EarFlipsWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import EarFlips.AccountsFixtures
  import EarFlips.CatalogFixtures
  import EarFlips.VoiceFixtures

  setup do
    original_config = Application.get_env(:ear_flips, EarFlips.Honcho)
    original_openai_config = Application.get_env(:ear_flips, EarFlips.OpenAI)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.Honcho, original_config)
      Application.put_env(:ear_flips, EarFlips.OpenAI, original_openai_config)
    end)
  end

  test "people index requires authentication", %{conn: conn} do
    assert {:error, {:redirect, %{to: path}}} = live(conn, ~p"/people")
    assert path == ~p"/users/log-in"
  end

  test "people index renders scoped people", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi"})
    other_person = person_fixture(user_scope_fixture(), %{name: "Hidden"})

    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/people")

    assert html =~ "People"
    assert html =~ person.name
    refute html =~ other_person.name
    assert has_element?(lv, "a[aria-current='page']", "People")
  end

  test "people index rows navigate to person detail", %{conn: conn} do
    user = user_fixture()

    person = person_fixture(user_scope_fixture(user), %{name: "Abi"})

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/people")

    assert has_element?(lv, "#person-#{person.id}[role='link'][phx-click]")
  end

  test "person detail renders selected person", %{conn: conn} do
    user = user_fixture()

    person =
      person_fixture(user_scope_fixture(user), %{
        name: "Abi",
        presence: "   # Presence\n## Voice\nAbi is warm, direct, and lightly playful."
      })

    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/people/#{person.id}")

    assert html =~ "Profile"
    assert html =~ "Abi"
    assert html =~ "Presence"
    assert html =~ "# Presence\n## Voice\nAbi is warm, direct, and lightly playful."
    assert html =~ "Inspect memory"
    assert has_element?(lv, "#person-conversation-actions", "Conversation with Abi")
    assert html =~ "Train Abi"
    assert html =~ "Test user conversation"
    refute has_element?(lv, "#person-create-conversation[href*='mode=author']")
    assert has_element?(lv, "#person-create-conversation[href='/people/#{person.slug}/train']")
    assert has_element?(lv, "#person-test-conversation[href*='mode=test']")
  end

  test "person guided pack card uses LiveView navigation", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Abi", slug: "abi"})

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/people/#{person.id}")

    assert has_element?(
             lv,
             "#person-create-conversation[data-phx-link='redirect'][href='/people/abi/train']"
           )

    assert {:error, {:live_redirect, %{to: path}}} =
             lv
             |> element("#person-create-conversation")
             |> render_click()

    assert path == ~p"/people/#{person.slug}/train"
  end

  test "person detail crafts and applies a Presence draft asynchronously", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Dan", slug: "dan"})

    {:ok, _result} =
      EarFlips.Training.accept_guided_answer(
        scope,
        person,
        "presence_values_social_views",
        "values_big_topics_homosexuality",
        "I bloody love them. People are people."
      )

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      generator: fn _model, messages, _opts ->
        [_system_message, user_message] = messages
        assert user_message.content =~ "I bloody love them"
        {:ok, "# Presence\n## Essence\nDan is warm, blunt, and affirming."}
      end
    )

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/people/#{person.id}")

    refute has_element?(lv, "#presence-crafter-panel")
    assert has_element?(lv, "#person-profile-presence #presence-craft-button", "Craft Presence")

    lv
    |> element("#presence-craft-button")
    |> render_click()

    html = render_async(lv)
    assert html =~ "Dan is warm, blunt, and affirming."
    assert has_element?(lv, "#person-profile-presence #presence-craft-preview-form")

    lv
    |> form("#presence-craft-preview-form", %{
      "presence_craft" => %{"presence" => "# Presence\n## Essence\nEdited and approved."}
    })
    |> render_submit()

    assert EarFlips.Catalog.get_person!(scope, person.id).presence ==
             "# Presence\n## Essence\nEdited and approved."
  end

  test "person detail hides author voice mode from testers", %{conn: conn} do
    owner = user_fixture()
    tester = user_fixture()
    person = person_fixture(user_scope_fixture(owner), %{name: "Abi"})
    {:ok, _authorization} = EarFlips.Catalog.authorize_person(person, tester.id, "tester")

    {:ok, lv, _html} =
      conn
      |> log_in_user(tester)
      |> live(~p"/people/#{person.id}")

    refute has_element?(lv, "#person-create-conversation")
    assert has_element?(lv, "#person-conversation-actions", "Conversation with Abi")
    assert has_element?(lv, "#person-test-conversation[href*='mode=test']")
  end

  test "creates a person", %{conn: conn} do
    user = user_fixture()

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/people/new")

    result =
      lv
      |> form("#person-form", %{
        "person" => %{
          "name" => "New Abi",
          "slug" => "new-abi",
          "role" => "seed_person",
          "bio" => "A new seed personality.",
          "presence" => "## Identity\nNew Abi has a clear canonical presence.",
          "honcho_person_id" => "honcho-new-abi",
          "voice_id" => "PIGsltMj3gFMR34aFDI3",
          "speech_engine_id" => "seng_new_abi",
          "active" => "true"
        }
      })
      |> render_submit()

    assert {:error, {:live_redirect, %{to: path}}} = result
    assert path =~ "/people/"
  end

  test "edits a person", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Abi"})

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/people/#{person.id}/edit")

    result =
      lv
      |> form("#person-form", %{
        "person" => %{
          "name" => "Edited Abi",
          "slug" => person.slug,
          "role" => person.role,
          "bio" => "Updated bio.",
          "presence" => "## Voice\nEdited Abi answers directly and warmly.",
          "voice_id" => "updated-voice-id",
          "speech_engine_id" => "seng_updated_abi",
          "active" => "true"
        }
      })
      |> render_submit()

    assert {:error, {:live_redirect, %{to: path}}} = result
    assert path == ~p"/people/#{person.id}"

    assert EarFlips.Catalog.get_person!(user_scope_fixture(user), person.id).voice_id ==
             "updated-voice-id"

    assert EarFlips.Catalog.get_person!(user_scope_fixture(user), person.id).speech_engine_id ==
             "seng_updated_abi"

    assert EarFlips.Catalog.get_person!(user_scope_fixture(user), person.id).presence ==
             "## Voice\nEdited Abi answers directly and warmly."
  end

  test "grants and revokes person access", %{conn: conn} do
    owner = user_fixture()
    viewer = user_fixture()
    person = person_fixture(user_scope_fixture(owner), %{name: "Abi"})

    {:ok, lv, html} =
      conn
      |> log_in_user(owner)
      |> live(~p"/people/#{person.id}")

    assert html =~ "Access"

    html =
      lv
      |> form("#person-access-form", %{
        "access" => %{"email" => viewer.email, "role" => "viewer"}
      })
      |> render_submit()

    assert html =~ viewer.email
    assert html =~ "viewer"

    authorization =
      user_scope_fixture(owner)
      |> EarFlips.Catalog.list_person_authorizations(person)
      |> Enum.find(&(&1.user_id == viewer.id))

    html =
      lv
      |> element("button[phx-value-id='#{authorization.id}']", "Revoke")
      |> render_click()

    refute html =~ viewer.email
  end

  test "memory inspection renders selected person and configuration state", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Abi", honcho_person_id: nil})

    {:ok, _lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/memory?person_id=#{person.id}")

    assert html =~ "Memory"
    assert html =~ "Abi"
    assert html =~ "Honcho person ID is missing"
    assert html =~ "Create Honcho peer"
  end

  test "creates missing Honcho peer from memory inspection", %{conn: conn} do
    plug = fn
      %{method: "POST"} = conn ->
        assert conn.request_path =~ "/workspaces/workspace-1/peers"
        assert Jason.decode!(Req.Test.raw_body(conn))["id"] == "abi"

        Req.Test.json(conn, %{
          "id" => "abi",
          "workspace_id" => "workspace-1",
          "metadata" => %{},
          "configuration" => %{}
        })

      %{method: "GET"} = conn ->
        assert conn.request_path =~ "/workspaces/workspace-1/peers/abi/context"

        Req.Test.json(conn, %{
          "peer_id" => "abi",
          "representation" => "Abi is ready.",
          "peer_card" => []
        })
    end

    Application.put_env(:ear_flips, EarFlips.Honcho,
      api_key: "honcho-key",
      workspace_id: "workspace-1",
      base_url: "https://api.honcho.test/v3",
      req_options: [plug: plug]
    )

    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi", slug: "abi", honcho_person_id: nil})

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/memory?person_id=#{person.id}")

    html =
      lv
      |> element("button", "Create Honcho peer")
      |> render_click()

    assert html =~ "Honcho peer created"
    assert html =~ "Loaded"
    assert html =~ "Abi is ready"
    assert EarFlips.Catalog.get_person!(scope, person.id).honcho_person_id == "abi"
  end

  test "memory inspection summarizes current user relationship memory", %{conn: conn} do
    user = user_fixture()
    {:ok, user} = EarFlips.Accounts.update_user_honcho_peer(user, "user_#{user.id}")
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi", slug: "abi", honcho_person_id: "abi"})

    session_id = "voice_user_#{user.id}_person_#{person.id}"

    plug = fn conn ->
      case {conn.method, conn.request_path} do
        {"GET", "/v3/workspaces/workspace-1/peers/abi/context"} ->
          Req.Test.json(conn, %{
            "peer_id" => "abi",
            "peer_card" => ["Name: Abi"],
            "representation" => "Abi is ready."
          })

        {"GET", path} ->
          assert path == "/v3/workspaces/workspace-1/sessions/#{session_id}/context"

          Req.Test.json(conn, %{
            "id" => session_id,
            "messages" => [
              %{"peer_id" => "user_#{user.id}", "content" => "I want to meditate."},
              %{"peer_id" => "abi", "content" => "Let's begin with one slow breath."}
            ]
          })
      end
    end

    Application.put_env(:ear_flips, EarFlips.Honcho,
      api_key: "honcho-key",
      workspace_id: "workspace-1",
      base_url: "https://api.honcho.test/v3",
      req_options: [plug: plug]
    )

    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/memory?person_id=#{person.id}")

    assert html =~ "Current user relationship"
    assert has_element?(lv, "#relationship-memory-panel")
    assert has_element?(lv, "#relationship-message-count", "2")
    assert has_element?(lv, "#relationship-latest-user", "I want to meditate.")
    assert has_element?(lv, "#relationship-latest-person", "Let's begin with one slow breath.")
    assert html =~ "Raw relationship context"
  end

  test "saves Abi master peer card from memory inspection", %{conn: conn} do
    card_after_save = [
      "Name: Abi",
      "TRAIT: Warm, direct, and playful",
      "INSTRUCTION: Stay grounded in the user's context"
    ]

    plug = fn
      %{method: "GET"} = conn ->
        assert conn.request_path =~ "/workspaces/workspace-1/peers/abi/context"

        Req.Test.json(conn, %{
          "peer_id" => "abi",
          "target_id" => "abi",
          "representation" => "Abi is an attentive AI personality.",
          "peer_card" => card_after_save
        })

      %{method: "PUT"} = conn ->
        assert conn.request_path =~ "/workspaces/workspace-1/peers/abi/card"

        assert Jason.decode!(Req.Test.raw_body(conn)) == %{
                 "peer_card" => card_after_save
               }

        Req.Test.json(conn, %{"peer_card" => card_after_save})
    end

    Application.put_env(:ear_flips, EarFlips.Honcho,
      api_key: "honcho-key",
      workspace_id: "workspace-1",
      base_url: "https://api.honcho.test/v3",
      req_options: [plug: plug]
    )

    user = user_fixture()

    person =
      person_fixture(user_scope_fixture(user), %{
        name: "Abi",
        slug: "abi",
        honcho_person_id: "abi"
      })

    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/memory?person_id=#{person.id}")

    assert html =~ "Master peer card"
    assert html =~ "Abi is an attentive AI personality."

    html =
      lv
      |> form("#peer-card-form", %{
        "peer_card" => %{
          "facts" => Enum.join(card_after_save, "\n")
        }
      })
      |> render_submit()

    assert html =~ "Peer card saved"
    assert html =~ "TRAIT: Warm, direct, and playful"
  end

  test "voice session list renders scoped sessions", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi"})

    voice_session =
      voice_session_fixture(%{
        user_id: user.id,
        person_id: person.id,
        status: "active",
        honcho_session_id: "voice_user_#{user.id}_person_#{person.id}",
        metadata: %{
          "openai" => %{"model" => "gpt-5-mini", "reasoning_effort" => "low"}
        }
      })

    other_voice_session = voice_session_fixture(%{status: "ended"})

    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/voice-sessions")

    assert html =~ "Voice sessions"
    assert html =~ "Start new conversations from a person"
    refute has_element?(lv, "a", "Test voice")
    assert has_element?(lv, "a[aria-current='page']", "Voice sessions")
    assert html =~ voice_session.conversation_id
    assert has_element?(lv, "#voice-session-#{voice_session.id}[role='link'][tabindex='0']")
    assert has_element?(lv, "#voice-session-#{voice_session.id}[phx-click]")
    refute has_element?(lv, "#voice-session-detail-#{voice_session.id}")
    assert html =~ "voice_user_"
    assert html =~ "gpt-5-mini"
    assert html =~ "low"
    refute html =~ other_voice_session.conversation_id
  end

  test "voice session detail renders transcript and diagnostics", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Abi"})

    voice_session =
      voice_session_fixture(%{
        user_id: user.id,
        person_id: person.id,
        mode: "test",
        status: "ended",
        conversation_id: "conv_123",
        honcho_session_id: "voice_user_#{user.id}_person_#{person.id}",
        metadata: %{
          "elevenlabs" => %{"voice_id" => "PIGsltMj3gFMR34aFDI3"},
          "openai" => %{"model" => "gpt-5-mini", "reasoning_effort" => "low", "max_tokens" => 160},
          "honcho" => %{
            "memory" => %{
              "master_context" => %{"peer_card" => ["Name: Abi"]},
              "relationship_context" => %{"messages" => []}
            }
          }
        },
        transcript: %{
          "events" => [
            %{
              "type" => "user_transcript",
              "user_transcript" => [%{"role" => "user", "content" => "I want to meditate."}]
            },
            %{
              "type" => "agent_response",
              "content" => "Let's begin with one slow breath."
            }
          ]
        },
        ended_at: ~U[2026-05-26 13:40:00.000000Z]
      })

    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/voice-sessions/#{voice_session.id}")

    assert html =~ "Voice session"
    assert html =~ "Abi"
    assert html =~ "conv_123"
    assert has_element?(lv, "#voice-session-honcho-id", "voice_user_")
    assert has_element?(lv, "#voice-session-engine", "PIGsltMj3gFMR34aFDI3")
    assert has_element?(lv, "#voice-session-engine", "gpt-5-mini")
    assert has_element?(lv, "#voice-session-engine", "low")
    assert has_element?(lv, "#voice-session-engine", "160")
    assert has_element?(lv, "#voice-session-transcript", "I want to meditate.")
    assert has_element?(lv, "#voice-session-transcript", "Let's begin with one slow breath.")
    assert has_element?(lv, "#voice-session-memory", "Master keys")
    assert has_element?(lv, "#voice-session-memory", "Relationship keys")
  end

  test "voice test renders selected person and browser hook", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Abi"})

    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(~p"/voice-sessions/test?person_id=#{person.id}&mode=author")

    assert html =~ "People"
    assert html =~ "Train personality"
    assert html =~ "Abi"
    assert html =~ "Train Abi"
    assert html =~ "Talk as a user"
    assert html =~ "Authoring mode"
    assert html =~ "Authoring conversation"
    refute has_element?(lv, "#voice-session-engine-summary")
    refute has_element?(lv, "#voice-mode-author + #voice-mode-test + span", "Phoenix agent")
    assert has_element?(lv, "#voice-openai-model-select")
    assert has_element?(lv, "#voice-openai-reasoning-select")
    assert has_element?(lv, "#voice-openai-max-tokens")
    assert has_element?(lv, "a[aria-current='page']", "People")
    assert has_element?(lv, "#voice-test-session[phx-hook='VoiceTestSession']")
    assert has_element?(lv, "#voice-test-session[data-person-id='#{person.id}']")
    assert has_element?(lv, "#voice-test-session[data-mode='author']")
    assert has_element?(lv, "#voice-mode-author")
    assert has_element?(lv, "#voice-mode-test")
    assert has_element?(lv, "#voice-test-start")
    assert has_element?(lv, "#voice-test-end")
  end

  test "voice test falls back to test mode for testers requesting author mode", %{conn: conn} do
    owner = user_fixture()
    tester = user_fixture()
    person = person_fixture(user_scope_fixture(owner), %{name: "Abi"})
    {:ok, _authorization} = EarFlips.Catalog.authorize_person(person, tester.id, "tester")

    {:ok, lv, _html} =
      conn
      |> log_in_user(tester)
      |> live(~p"/voice-sessions/test?person_id=#{person.id}&mode=author")

    assert has_element?(lv, "#voice-test-session[data-mode='test']")
    refute has_element?(lv, "#voice-mode-author")
    assert has_element?(lv, "#voice-mode-test")
  end
end
