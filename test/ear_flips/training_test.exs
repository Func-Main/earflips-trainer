defmodule EarFlips.TrainingTest do
  use EarFlips.DataCase

  import EarFlips.AccountsFixtures
  import EarFlips.CatalogFixtures

  alias EarFlips.Training
  alias EarFlips.Training.ContentImporter

  @config %{
    api_key: "honcho-key",
    workspace_id: "workspace-1",
    base_url: "https://api.honcho.test/v3"
  }

  test "default collections include master pack and two presence packs" do
    slugs = Training.list_packs() |> Enum.map(& &1.slug)

    assert "master_pack" in slugs
    assert "presence_big_five" in slugs
    assert "presence_communication_style" in slugs
    assert "presence_values_social_views" in slugs
    refute "values_and_social_views" in slugs
  end

  test "presence big five pack exposes twenty compact personality prompts" do
    pack = Training.get_pack!("presence_big_five")

    assert pack.title == "Presence: The Big Five"
    assert pack.description =~ "Presence profile"
    assert pack.metadata["framework"] == "big_five"
    assert length(pack.cards) == 20

    assert pack.categories |> Enum.map(& &1.slug) == [
             "openness",
             "conscientiousness",
             "extraversion",
             "agreeableness",
             "neuroticism"
           ]

    first_card = Training.card_at(pack, 0)

    assert first_card.id == "big_five_openness_curiosity"
    assert first_card.category == "openness"

    assert first_card.prompt_text ==
             "When you encounter unfamiliar ideas, art, cultures, or ways of living, how curious are you rather than dismissive?"

    assert first_card.hint_text == "1 = not at all like me, 7 = very much like me"
    assert first_card.learning_types == ["presence", "personality"]

    reverse_card = Enum.find(pack.cards, &(&1.id == "big_five_neuroticism_reverse_steadiness"))

    assert reverse_card.hint_text ==
             "Reverse scored. 1 = not at all like me, 7 = very much like me"
  end

  test "presence communication style pack includes observable humor prompts" do
    pack = Training.get_pack!("presence_communication_style")

    assert pack.title == "Presence: Communication Style"
    assert pack.description =~ "uses humor"
    assert pack.metadata["framework"] == "observational_communication_style"
    assert pack.metadata["includes_humor"] == true
    assert length(pack.cards) == 20

    assert pack.categories |> Enum.map(& &1.slug) == [
             "explanation",
             "information_and_uncertainty",
             "social_response",
             "repair_and_feedback",
             "humor_and_play"
           ]

    first_card = Training.card_at(pack, 0)

    assert first_card.id == "communication_explain_to_teenager"
    assert first_card.category == "explanation"
    assert first_card.learning_types == ["presence", "style", "communication"]

    humor_card = Enum.find(pack.cards, &(&1.id == "communication_humor_playful_reply"))

    assert humor_card.category == "humor_and_play"

    assert humor_card.prompt_text ==
             "A friend says, 'I have made a terrible life choice: I ordered a salad.' What do you say back?"

    assert humor_card.hint_text =~ "Observe banter"
  end

  test "presence values and social views pack exposes scenario prompts" do
    pack = Training.get_pack!("presence_values_social_views")

    assert pack.title == "Presence: Values and Social Views"
    assert pack.description =~ "moral priorities"
    assert pack.metadata["framework"] == "observational_values_social_views"
    assert pack.metadata["research_basis"] == "moral_foundations_schwartz_values"
    assert length(pack.cards) == 30

    assert pack.categories |> Enum.map(& &1.slug) == [
             "care_and_harm",
             "fairness_and_liberty",
             "conflict_and_respect",
             "responsibility_and_community",
             "tradition_and_change",
             "future_and_technology",
             "power_and_public_life",
             "big_political_topics"
           ]

    first_card = Training.card_at(pack, 0)

    assert first_card.id == "values_care_mocked_identity"
    assert first_card.category == "care_and_harm"
    assert first_card.learning_types == ["presence", "values", "social_views"]

    power_card = Enum.find(pack.cards, &(&1.id == "values_power_charged_issue"))

    assert power_card.category == "power_and_public_life"

    assert power_card.prompt_text ==
             "Which social or political issue is hardest for you to discuss calmly, and why?"

    assert power_card.hint_text =~ "Observe emotional charge"

    ubi_card = Enum.find(pack.cards, &(&1.id == "values_big_topics_universal_basic_income"))

    assert ubi_card.category == "big_political_topics"
    assert ubi_card.prompt_text == "What do you think about universal basic income?"
    assert ubi_card.hint_text =~ "Observe economic assumptions"
  end

  test "master pack CSV imports as a training collection with categories prompts and hints" do
    path = Path.expand("../../priv/training_content/master_pack.csv", __DIR__)

    assert %{rows: 50} =
             ContentImporter.import_csv!(path,
               slug: "master_pack",
               title: "Master Pack",
               description: "Imported question library from the original master pack CSV.",
               learning_types: ["personality", "style"]
             )

    pack = Training.get_pack!("master_pack")

    assert pack.title == "Master Pack"
    assert length(pack.categories) == 5
    assert length(pack.cards) == 50

    assert pack.categories |> Enum.map(& &1.slug) == [
             "love_relationships",
             "philosophy_personality",
             "work_money",
             "friends_family",
             "creative_minds"
           ]

    first_card = Training.card_at(pack, 0)

    assert first_card.category == "love_relationships"

    assert first_card.prompt_text ==
             "If you could get rid of one bit of emotional baggage by the end of this sentence what would it be?"

    assert first_card.hint_text == nil
    assert first_card.learning_types == ["personality", "style"]
    assert first_card.metadata["source_uuid"] == "000172de-e680-4f1c-afb1-50e453cb0aa0"

    hinted_card =
      Enum.find(
        pack.cards,
        &(&1.prompt_text ==
            "When was the last time you stepped outside of your comfort zone to try something new?")
      )

    assert hinted_card.hint_text == "What are you going to do next?"
    assert hinted_card.metadata["category_source_id"] == "ed678dea-0cbb-4868-97a9-b75e7173e859"

    assert Enum.any?(
             pack.cards,
             &(&1.prompt_text ==
                 "What three things give your life the most meaning at the moment?")
           )
  end

  test "guided session id is deterministic for creator person and pack" do
    scope = user_scope_fixture()
    person = person_fixture(scope, %{honcho_person_id: "ear_flips_person_dan"})

    assert Training.guided_session_id(scope.user, person, "master_pack") ==
             "ear_flips_guided_training_user_#{scope.user.id}_ear_flips_person_dan_master_pack"

    assert Training.guided_session_id(scope.user, person, "master_pack") =~
             ~r/^[a-zA-Z0-9_-]+$/
  end

  test "classify_voice_turn identifies guided training controls" do
    assert Training.classify_voice_turn("accept that").command == :accept
    assert Training.classify_voice_turn("redo").command == :redo
    assert Training.classify_voice_turn("skip this").command == :skip
    assert Training.classify_voice_turn("next card").command == :skip

    assert %{
             intent: :control,
             command: :read_card,
             card_id: "views_on_homosexuality",
             prompt: "What are your views on homosexuality?"
           } =
             Training.classify_voice_turn("""
             [EARFLIPS_GUIDED_TRAINING_CONTROL]
             Command: read_card
             Card ID: views_on_homosexuality
             Prompt: What are your views on homosexuality?
             """)
  end

  test "classify_voice_turn separates complete answers from noise and incomplete turns" do
    assert %{intent: :noise} = Training.classify_voice_turn("Oh my God.")
    assert %{intent: :noise} = Training.classify_voice_turn("...")
    assert %{intent: :answer_incomplete} = Training.classify_voice_turn("Allah.")

    assert %{intent: :answer_complete, suggested_action: :await_accept} =
             Training.classify_voice_turn("I bloody love them. People are people.")
  end

  test "accept_guided_answer returns pending when Honcho is not configured" do
    scope = user_scope_fixture()
    person = person_fixture(scope, %{name: "Dan", honcho_person_id: "ear_flips_person_dan"})
    card = Training.card_at(Training.get_pack!("master_pack"), 0)

    assert {:ok, result} =
             Training.accept_guided_answer(
               scope,
               person,
               "master_pack",
               card.id,
               "I bloody love them. People are people."
             )

    assert result.status == :pending
    assert result.reason == :missing_config
    assert result.learned =~ "Dan gave a personality and style answer"
  end

  test "list_presence_craft_answers returns latest non-skipped guided answers" do
    scope = user_scope_fixture()
    person = person_fixture(scope, %{name: "Dan", honcho_person_id: "ear_flips_person_dan"})
    pack = Training.get_pack!("master_pack")
    first_card = Training.card_at(pack, 0)
    second_card = Training.card_at(pack, 1)

    assert {:ok, _result} =
             Training.accept_guided_answer(
               scope,
               person,
               pack.slug,
               first_card.id,
               "Earlier answer."
             )

    assert {:ok, latest_result} =
             Training.accept_guided_answer(
               scope,
               person,
               pack.slug,
               first_card.id,
               "People are people. Love who you love."
             )

    assert {:ok, _skipped_result} =
             Training.skip_guided_card(
               scope,
               person,
               pack.slug,
               second_card.id
             )

    assert [answer] = Training.list_presence_craft_answers(scope, person)
    assert answer.id == latest_result.answer.id
    assert answer.transcript == "People are people. Love who you love."
  end

  test "accept_guided_answer writes attributed message and returns context summary" do
    scope = user_scope_fixture()

    person =
      person_fixture(scope, %{name: "Dan", slug: "dan", honcho_person_id: "ear_flips_person_dan"})

    session_id =
      "ear_flips_guided_training_user_#{scope.user.id}_ear_flips_person_dan_master_pack"

    encoded_session_id = URI.encode_www_form(session_id)
    peers_path = "/v3/workspaces/workspace-1/sessions/#{encoded_session_id}/peers"
    messages_path = "/v3/workspaces/workspace-1/sessions/#{encoded_session_id}/messages"
    context_path = "/v3/workspaces/workspace-1/sessions/#{encoded_session_id}/context"

    assert {:ok, previous} =
             Training.accept_guided_answer(
               scope,
               person,
               "master_pack",
               Training.card_at(Training.get_pack!("master_pack"), 0).id,
               "Earlier answer."
             )

    previous_answer = previous.answer

    plug = fn conn ->
      case {conn.method, conn.request_path} do
        {"POST", "/v3/workspaces/workspace-1/peers"} ->
          assert Jason.decode!(Req.Test.raw_body(conn))["id"] == "user_#{scope.user.id}"
          Req.Test.json(conn, %{"id" => "user_#{scope.user.id}"})

        {"POST", "/v3/workspaces/workspace-1/sessions"} ->
          body = Jason.decode!(Req.Test.raw_body(conn))
          assert body["id"] == session_id
          assert body["metadata"]["source"] == "ear_flips_guided_training"
          assert body["metadata"]["pack_slug"] == "master_pack"
          Req.Test.json(conn, %{"id" => session_id})

        {"POST", ^peers_path} ->
          assert Jason.decode!(Req.Test.raw_body(conn)) == %{
                   "user_#{scope.user.id}" => %{"observe_others" => true},
                   "ear_flips_person_dan" => %{"observe_others" => true}
                 }

          Req.Test.json(conn, %{"ok" => true})

        {"POST", ^messages_path} ->
          %{"messages" => [message]} = Jason.decode!(Req.Test.raw_body(conn))
          assert message["peer_id"] == "user_#{scope.user.id}"
          assert message["content"] =~ "GUIDED_TRAINING_ANSWER"
          assert message["content"] =~ "person: Dan"
          assert message["content"] =~ "card_id: #{previous_answer.card_id}"
          assert message["content"] =~ "revision: 2"
          assert message["content"] =~ "supersedes: #{previous_answer.id}"
          assert message["content"] =~ "Do not treat it as a general chat message"
          assert message["metadata"]["person_slug"] == "dan"
          assert message["metadata"]["learning_types"] == ["personality", "style"]
          assert message["metadata"]["revision"] == 2
          assert message["metadata"]["supersedes"] == previous_answer.id
          Req.Test.json(conn, %{"created" => 1})

        {"GET", ^context_path} ->
          Req.Test.json(conn, %{"summary" => "Dan is warmly affirming and direct."})
      end
    end

    assert {:ok, result} =
             Training.accept_guided_answer(
               scope,
               person,
               "master_pack",
               previous_answer.card_id,
               "I bloody love them. People are people.",
               config: @config,
               req_options: [plug: plug]
             )

    assert result.status == :applied
    assert result.learned == "Dan is warmly affirming and direct."
    assert result.answer.revision == 2
    assert result.answer.supersedes_id == previous_answer.id
  end
end
