defmodule EarFlips.Training do
  @moduledoc """
  DB-backed training content and guided training Honcho write helpers.
  """

  require Logger

  import Ecto.Query, warn: false

  alias EarFlips.Accounts
  alias EarFlips.Accounts.Scope
  alias EarFlips.Accounts.User
  alias EarFlips.Catalog
  alias EarFlips.Catalog.Person
  alias EarFlips.Honcho.Client
  alias EarFlips.Repo
  alias EarFlips.Training.GuidedTrainingAnswer
  alias EarFlips.Training.TrainingCategory
  alias EarFlips.Training.TrainingCollection
  alias EarFlips.Training.TrainingPrompt

  @default_collection_slug "master_pack"
  @default_collection_path Path.expand(
                             "../../priv/training_content/master_pack.csv",
                             __DIR__
                           )
  @presence_big_five_collection_slug "presence_big_five"
  @presence_big_five_collection_path Path.expand(
                                       "../../priv/training_content/presence_big_five.csv",
                                       __DIR__
                                     )
  @communication_style_collection_slug "presence_communication_style"
  @communication_style_collection_path Path.expand(
                                         "../../priv/training_content/presence_communication_style.csv",
                                         __DIR__
                                       )
  @presence_values_collection_slug "presence_values_social_views"
  @presence_values_collection_path Path.expand(
                                     "../../priv/training_content/presence_values_social_views.csv",
                                     __DIR__
                                   )
  @presence_big_five_key_overrides %{
    "When you encounter unfamiliar ideas, art, cultures, or ways of living, how curious are you rather than dismissive?" =>
      "big_five_openness_curiosity",
    "How often do you enjoy abstract, philosophical, or big-picture conversations?" =>
      "big_five_openness_abstract",
    "How much do you seek novelty, experimentation, or unusual experiences in daily life?" =>
      "big_five_openness_novelty",
    "How often do you prefer familiar routines and proven methods over exploring new possibilities?" =>
      "big_five_openness_reverse_routine",
    "When you say you will do something, how reliably do you follow through without being chased?" =>
      "big_five_conscientiousness_follow_through",
    "How naturally do you organize your time, space, tasks, or plans?" =>
      "big_five_conscientiousness_organization",
    "When work becomes boring or difficult, how well do you keep going anyway?" =>
      "big_five_conscientiousness_persistence",
    "How often do you act on impulse and clean up the consequences later?" =>
      "big_five_conscientiousness_reverse_impulse",
    "How energized do you feel after spending time with groups of people?" =>
      "big_five_extraversion_group_energy",
    "In social settings, how often do you take initiative by starting conversations, introducing people, or making plans?" =>
      "big_five_extraversion_initiative",
    "How comfortable are you expressing enthusiasm, humor, or warmth openly?" =>
      "big_five_extraversion_expressiveness",
    "How much do you prefer quiet solitude over active social engagement?" =>
      "big_five_extraversion_reverse_solitude",
    "When someone is struggling, how quickly do you feel concern and want to help?" =>
      "big_five_agreeableness_compassion",
    "In disagreements, how much do you try to be tactful and preserve the relationship?" =>
      "big_five_agreeableness_tact",
    "How willing are you to assume good intent before judging someone harshly?" =>
      "big_five_agreeableness_trust",
    "How often do you enjoy debating, challenging, or pushing back even if it creates tension?" =>
      "big_five_agreeableness_reverse_challenge",
    "How easily do stress, uncertainty, or criticism get under your skin?" =>
      "big_five_neuroticism_stress_reactivity",
    "How often do you replay worries, mistakes, or awkward moments in your head?" =>
      "big_five_neuroticism_rumination",
    "When emotions hit hard, how quickly do they shift your mood or behavior?" =>
      "big_five_neuroticism_volatility",
    "Under pressure, how calm and emotionally steady do you usually remain?" =>
      "big_five_neuroticism_reverse_steadiness"
  }
  @communication_style_key_overrides %{
    "Explain something you know well to a smart teenager who has never heard of it." =>
      "communication_explain_to_teenager",
    "Give me the short version of a complicated opinion you hold." =>
      "communication_short_complicated_opinion",
    "Teach me one rule of thumb you use in life or work." => "communication_rule_of_thumb",
    "Explain the difference between two things people often confuse." =>
      "communication_distinguish_confusing_things",
    "Someone asks you a factual question, but you are only 60 percent sure of the answer. What do you say?" =>
      "communication_uncertain_answer",
    "Talk through how you would make a decision with incomplete information." =>
      "communication_incomplete_information",
    "Summarize a film, book, game, or show you like in under a minute." =>
      "communication_concise_summary",
    "Recommend something you genuinely enjoy, and explain why someone else might like it." =>
      "communication_recommendation",
    "A friend says, 'I am overwhelmed and I do not know what to do.' How do you respond?" =>
      "communication_overwhelmed_friend",
    "You disagree with someone you like. What would you actually say?" =>
      "communication_disagree_with_friend",
    "You disagree with someone who is being arrogant. What would you actually say?" =>
      "communication_disagree_with_arrogance",
    "You need to say no to a request without making it a big drama. What do you say?" =>
      "communication_say_no",
    "Someone misunderstood you and is annoyed. How do you clarify what you meant?" =>
      "communication_clarify_misunderstanding",
    "Give your honest reaction to a bad idea without being needlessly cruel." =>
      "communication_bad_idea_feedback",
    "Someone asks you for advice, but you think they mostly need comfort. What do you say?" =>
      "communication_advice_vs_comfort",
    "Answer this however you naturally would: What do you think I am missing?" =>
      "communication_missing_context",
    "Tell me a funny observation you might actually say in conversation." =>
      "communication_humor_observation",
    "A friend says, 'I have made a terrible life choice: I ordered a salad.' What do you say back?" =>
      "communication_humor_playful_reply",
    "Lighten a tense moment without dismissing the problem." => "communication_humor_tension",
    "Affectionately tease a close friend who is late again." => "communication_humor_teasing"
  }
  @presence_values_key_overrides %{
    "A child is being mocked for something about their background or identity. What do you say or do?" =>
      "values_care_mocked_identity",
    "Someone makes a joke that gets a laugh but clearly hurts one person in the room. What happens next?" =>
      "values_care_harmful_joke",
    "Two people worked equally hard, but one had a much easier starting point. What would fairness require?" =>
      "values_fairness_unequal_start",
    "A rule is technically being followed, but the outcome feels wrong. How do you judge it?" =>
      "values_fairness_rule_vs_outcome",
    "When should personal freedom give way to protecting other people?" =>
      "values_liberty_safety_tradeoff",
    "Someone says something offensive but not directly threatening. What response feels right to you?" =>
      "values_liberty_offensive_speech",
    "You strongly disagree with someone close to you about a social issue. What do you actually say?" =>
      "values_disagreement_close_person",
    "What does a real apology need to include before you trust it?" =>
      "values_disagreement_apology",
    "A wealthy person says they earned everything and owe society nothing. How do you respond?" =>
      "values_responsibility_wealth",
    "What should society owe to people who cannot work?" => "values_responsibility_cannot_work",
    "What kind of obligation do people have to strangers in their community?" =>
      "values_community_strangers",
    "What public behavior instantly earns your respect?" => "values_community_public_respect",
    "A tradition matters deeply to your family, but it feels outdated to you. How do you handle that?" =>
      "values_tradition_family_tension",
    "When is it worth breaking a social rule?" => "values_tradition_breaking_rules",
    "What personal sacrifice would you actually make for the environment?" =>
      "values_future_environment_sacrifice",
    "What do we owe to people who will be alive after we are gone?" =>
      "values_future_generations",
    "What should people be allowed to keep private in a very public digital world?" =>
      "values_technology_privacy",
    "How do you decide what information to trust online?" => "values_technology_trust",
    "A leader you admire does something morally disappointing. What changes for you?" =>
      "values_power_disappointed_leader",
    "Which social or political issue is hardest for you to discuss calmly, and why?" =>
      "values_power_charged_issue",
    "What are your views on homosexuality and same-sex relationships?" =>
      "values_big_topics_homosexuality",
    "What do you think about universal basic income?" =>
      "values_big_topics_universal_basic_income",
    "What should a country owe to immigrants and refugees?" =>
      "values_big_topics_immigration_refugees",
    "Should healthcare be treated more like a public right or a private service?" =>
      "values_big_topics_healthcare",
    "How do you think society should approach abortion and reproductive autonomy?" =>
      "values_big_topics_abortion",
    "What is the fairest way to tax wealth and high incomes?" => "values_big_topics_tax_wealth",
    "What should policing and criminal justice prioritize: punishment, deterrence, rehabilitation, protection, or something else?" =>
      "values_big_topics_criminal_justice",
    "What role should religion have in government and public policy?" =>
      "values_big_topics_religion_government",
    "How much should people be expected to change their lives because of climate change?" =>
      "values_big_topics_climate_change",
    "How should society respond if AI and automation make many jobs unnecessary?" =>
      "values_big_topics_ai_automation"
  }
  @guided_control_prefix "[EARFLIPS_GUIDED_TRAINING_CONTROL]"

  def list_packs do
    ensure_default_training_content!()

    TrainingCollection
    |> where([collection], collection.active == true)
    |> order_by([collection], asc: collection.title)
    |> preload([:categories, :prompts])
    |> Repo.all()
    |> Enum.map(&collection_to_pack/1)
  end

  def list_pack_summaries do
    ensure_default_training_content!()

    TrainingCollection
    |> where([collection], collection.active == true)
    |> order_by([collection], asc: collection.title)
    |> Repo.all()
    |> Enum.map(&collection_to_pack_summary/1)
  end

  def get_pack(slug) when is_binary(slug) do
    ensure_default_training_content!()

    TrainingCollection
    |> where([collection], collection.slug == ^slug and collection.active == true)
    |> preload([:categories, :prompts])
    |> Repo.one()
    |> case do
      nil -> nil
      collection -> collection_to_pack(collection)
    end
  end

  def get_pack!(slug) do
    get_pack(slug) || raise ArgumentError, "unknown training pack #{inspect(slug)}"
  end

  def get_card!(pack_slug, card_id) do
    get_pack!(pack_slug).cards
    |> Enum.find(&(&1.id == card_id)) ||
      raise ArgumentError, "unknown training card #{inspect(card_id)}"
  end

  def card_at(pack, index) when is_map(pack) and is_integer(index) do
    pack.cards
    |> Enum.at(index)
  end

  def ensure_default_training_content! do
    ensure_csv_collection!(
      @default_collection_slug,
      @default_collection_path,
      title: "Master Pack",
      description: "Imported question library from the original master pack CSV.",
      learning_types: ["personality", "style"],
      metadata: %{"source_name" => "master_pack"}
    )

    ensure_csv_collection!(
      @presence_big_five_collection_slug,
      @presence_big_five_collection_path,
      title: "Presence: The Big Five",
      description:
        "Twenty compact prompts for approximating a Presence profile across the Big Five personality domains.",
      learning_types: ["presence", "personality"],
      key_overrides: @presence_big_five_key_overrides,
      metadata: %{
        "source_name" => "presence_big_five",
        "framework" => "big_five",
        "scale" => "1_to_7"
      }
    )

    ensure_csv_collection!(
      @communication_style_collection_slug,
      @communication_style_collection_path,
      title: "Presence: Communication Style",
      description:
        "Twenty observational prompts for capturing how someone explains, answers, repairs, supports, disagrees, and uses humor.",
      learning_types: ["presence", "style", "communication"],
      key_overrides: @communication_style_key_overrides,
      metadata: %{
        "source_name" => "presence_communication_style",
        "framework" => "observational_communication_style",
        "includes_humor" => true
      }
    )

    ensure_csv_collection!(
      @presence_values_collection_slug,
      @presence_values_collection_path,
      title: "Presence: Values and Social Views",
      description:
        "Twenty scenario prompts for observing someone's moral priorities, social instincts, and public-world values.",
      learning_types: ["presence", "values", "social_views"],
      key_overrides: @presence_values_key_overrides,
      metadata: %{
        "source_name" => "presence_values_social_views",
        "framework" => "observational_values_social_views",
        "research_basis" => "moral_foundations_schwartz_values"
      }
    )
  end

  defp ensure_csv_collection!(slug, path, opts) do
    unless Repo.exists?(from(collection in TrainingCollection, where: collection.slug == ^slug)) do
      EarFlips.Training.ContentImporter.import_csv!(path, Keyword.put(opts, :slug, slug))
    end
  end

  def seed_training_collection!(attrs) when is_map(attrs) do
    Repo.transaction(fn ->
      collection = upsert_training_collection!(attrs)
      categories = upsert_training_categories!(collection, Map.get(attrs, :categories, []))
      upsert_training_prompts!(collection, categories, Map.fetch!(attrs, :prompts))
      collection
    end)
    |> case do
      {:ok, collection} -> collection
      {:error, reason} -> raise "could not seed training collection: #{inspect(reason)}"
    end
  end

  def classify_voice_turn(transcript, card \\ nil) when is_binary(transcript) do
    text = String.trim(transcript)
    normalized = normalize_turn(text)

    cond do
      text == "" ->
        %{intent: :noise, transcript: "", confidence: 1.0, suggested_action: :ignore}

      String.starts_with?(text, @guided_control_prefix) ->
        classify_guided_control(text)

      control = control_command(normalized) ->
        %{intent: :control, command: control, transcript: text, confidence: 0.98}

      normalized == "" ->
        %{intent: :noise, transcript: text, confidence: 0.95, suggested_action: :ignore}

      noise?(normalized) ->
        %{intent: :noise, transcript: text, confidence: 0.92, suggested_action: :ignore}

      incomplete?(normalized) ->
        %{
          intent: :answer_incomplete,
          transcript: text,
          confidence: 0.74,
          suggested_action: :keep_listening
        }

      true ->
        %{
          intent: :answer_complete,
          transcript: text,
          confidence: answer_confidence(normalized, card),
          suggested_action: :await_accept
        }
    end
  end

  def guided_session_id(%User{} = user, %Person{} = person, pack_slug) do
    creator_peer_id = present_or_default(user.honcho_peer_id, default_user_peer_id(user))

    guided_session_id(creator_peer_id, person, pack_slug)
  end

  def guided_session_id(creator_peer_id, %Person{} = person, pack_slug)
      when is_binary(creator_peer_id) and is_binary(pack_slug) do
    person_peer_id = present_or_default(person.honcho_person_id, default_person_peer_id(person))

    "ear_flips_guided_training_#{creator_peer_id}_#{person_peer_id}_#{pack_slug}"
  end

  def prepare_guided_session(scope, person, pack_or_slug, opts \\ [])

  def prepare_guided_session(%Scope{} = scope, %Person{} = person, pack_slug, opts)
      when is_binary(pack_slug) do
    prepare_guided_session(scope, person, get_pack!(pack_slug), opts)
  end

  def prepare_guided_session(%Scope{} = scope, %Person{} = person, pack, opts)
      when is_map(pack) do
    if Client.configured?(Keyword.get(opts, :config, Client.config())) do
      with {:ok, prepared} <- ensure_guided_session(scope, person, pack, opts) do
        {:ok, Map.merge(prepared, %{status: :ready, pack: pack})}
      end
    else
      {:ok,
       %{
         status: :pending,
         reason: :missing_config,
         pack: pack,
         user: scope.user,
         person: person,
         honcho_session_id: guided_session_id(scope.user, person, pack.slug),
         context: nil
       }}
    end
  end

  def accept_guided_answer(
        %Scope{} = scope,
        %Person{} = person,
        pack_slug,
        card_id,
        transcript,
        opts \\ []
      )
      when is_binary(transcript) do
    transcript = String.trim(transcript)
    pack = get_pack!(pack_slug)
    card = get_card!(pack_slug, card_id)
    latest = latest_guided_answer(scope, person, pack.slug, card.id)
    revision = next_revision(latest)
    supersedes_id = latest && latest.id

    cond do
      transcript == "" ->
        {:error, :blank_transcript}

      not Client.configured?(Keyword.get(opts, :config, Client.config())) ->
        create_guided_answer_result(scope, person, pack, card, transcript, %{
          status: "pending",
          reason: :missing_config,
          revision: revision,
          supersedes_id: supersedes_id,
          honcho_session_id: guided_session_id(scope.user, person, pack.slug),
          context: nil,
          learned: fallback_learned(person, card, transcript),
          metadata: %{sync_error: "missing_config"}
        })

      true ->
        with {:ok, prepared} <- ensure_guided_session(scope, person, pack, opts),
             message =
               guided_answer_message(prepared.user, prepared.person, pack, card, transcript,
                 revision: revision,
                 supersedes: supersedes_id
               ),
             {:ok, response} <-
               Client.add_session_messages(prepared.honcho_session_id, [message], opts) do
          context_result = Client.get_session_context(prepared.honcho_session_id, %{}, opts)

          create_guided_answer_result(scope, prepared.person, pack, card, transcript, %{
            status: "applied",
            revision: revision,
            supersedes_id: supersedes_id,
            honcho_session_id: prepared.honcho_session_id,
            honcho_message_id: response_message_id(response),
            context: unwrap_context(context_result),
            learned: learned_from_context(context_result, prepared.person, card, transcript)
          })
        else
          {:error, reason} ->
            create_guided_answer_result(scope, person, pack, card, transcript, %{
              status: "failed",
              reason: reason,
              revision: revision,
              supersedes_id: supersedes_id,
              honcho_session_id: guided_session_id(scope.user, person, pack.slug),
              context: nil,
              learned: fallback_learned(person, card, transcript),
              metadata: %{sync_error: inspect(reason)}
            })
        end
    end
  end

  def record_guided_answer(
        %Scope{} = scope,
        %Person{} = person,
        pack_slug,
        card_id,
        transcript,
        opts \\ []
      )
      when is_binary(transcript) do
    transcript = String.trim(transcript)
    pack = get_pack!(pack_slug)
    card = get_card!(pack_slug, card_id)
    latest = latest_guided_answer(scope, person, pack.slug, card.id)

    if transcript == "" do
      {:error, :blank_transcript}
    else
      create_guided_answer_result(scope, person, pack, card, transcript, %{
        status: "pending",
        reason: :queued_sync,
        revision: next_revision(latest),
        supersedes_id: latest && latest.id,
        honcho_session_id:
          Keyword.get(opts, :honcho_session_id) ||
            guided_session_id(scope.user, person, pack.slug),
        context: nil,
        learned: fallback_learned(person, card, transcript),
        metadata: %{sync_state: "queued"}
      })
    end
  end

  def skip_guided_card(%Scope{} = scope, %Person{} = person, pack_slug, card_id, opts \\ []) do
    pack = get_pack!(pack_slug)
    card = get_card!(pack_slug, card_id)
    latest = latest_guided_answer(scope, person, pack.slug, card.id)

    create_guided_answer_result(scope, person, pack, card, "[skipped]", %{
      status: "skipped",
      revision: next_revision(latest),
      supersedes_id: latest && latest.id,
      honcho_session_id:
        Keyword.get(opts, :honcho_session_id) || guided_session_id(scope.user, person, pack.slug),
      context: nil,
      learned: "Skipped \"#{card.prompt_text}\".",
      metadata: %{skipped: true}
    })
  end

  def retry_guided_answer(%Scope{} = scope, %Person{} = person, answer_id, opts \\ [])
      when is_binary(answer_id) do
    with %GuidedTrainingAnswer{} = answer <- get_guided_answer(scope, person, answer_id),
         true <- answer.status in ["pending", "failed"] do
      pack = get_pack!(answer.pack_slug)
      card = get_card!(answer.pack_slug, answer.card_id)
      started_at = System.monotonic_time()

      Logger.info(
        "Honcho guided training sync started answer_id=#{answer.id} user_id=#{scope.user.id} person_id=#{person.id} pack_slug=#{answer.pack_slug} card_id=#{answer.card_id} revision=#{answer.revision}"
      )

      if Client.configured?(Keyword.get(opts, :config, Client.config())) do
        with {:ok, prepared} <- ensure_guided_session(scope, person, pack, opts),
             message =
               guided_answer_message(
                 prepared.user,
                 prepared.person,
                 pack,
                 card,
                 answer.transcript,
                 revision: answer.revision,
                 supersedes: answer.supersedes_id
               ),
             {:ok, response} <-
               Client.add_session_messages(prepared.honcho_session_id, [message], opts) do
          context_result = Client.get_session_context(prepared.honcho_session_id, %{}, opts)
          elapsed_ms = elapsed_ms(started_at)

          Logger.info(
            "Honcho guided training sync applied answer_id=#{answer.id} honcho_session_id=#{prepared.honcho_session_id} elapsed_ms=#{elapsed_ms} context_status=#{inspect(elem(context_result, 0))}"
          )

          update_guided_answer_result(answer, %{
            status: "applied",
            honcho_session_id: prepared.honcho_session_id,
            honcho_message_id: response_message_id(response),
            context: unwrap_context(context_result),
            learned:
              learned_from_context(context_result, prepared.person, card, answer.transcript),
            metadata:
              (answer.metadata || %{})
              |> Map.delete("sync_error")
              |> Map.put("sync_state", "applied")
              |> Map.put("sync_elapsed_ms", elapsed_ms)
          })
        else
          {:error, reason} ->
            elapsed_ms = elapsed_ms(started_at)

            Logger.warning(
              "Honcho guided training sync failed answer_id=#{answer.id} user_id=#{scope.user.id} person_id=#{person.id} pack_slug=#{answer.pack_slug} card_id=#{answer.card_id} revision=#{answer.revision} elapsed_ms=#{elapsed_ms} reason=#{inspect(reason)}"
            )

            update_guided_answer_result(answer, %{
              status: "failed",
              reason: reason,
              context: nil,
              learned: fallback_learned(person, card, answer.transcript),
              metadata:
                (answer.metadata || %{})
                |> Map.put("sync_error", inspect(reason))
                |> Map.put("sync_state", "failed")
                |> Map.put("sync_elapsed_ms", elapsed_ms)
            })
        end
      else
        Logger.warning(
          "Honcho guided training sync pending answer_id=#{answer.id} user_id=#{scope.user.id} person_id=#{person.id} pack_slug=#{answer.pack_slug} card_id=#{answer.card_id} revision=#{answer.revision} reason=missing_config"
        )

        update_guided_answer_result(answer, %{
          status: "pending",
          reason: :missing_config,
          context: nil,
          learned: fallback_learned(person, card, answer.transcript),
          metadata:
            (answer.metadata || %{})
            |> Map.put("sync_error", "missing_config")
            |> Map.put("sync_state", "pending")
        })
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :not_retryable}
    end
  end

  def list_guided_answer_history(%Scope{} = scope, %Person{} = person, pack_slug)
      when is_binary(pack_slug) do
    GuidedTrainingAnswer
    |> where(
      [answer],
      answer.person_id == ^person.id and
        answer.creator_user_id == ^scope.user.id and
        answer.pack_slug == ^pack_slug
    )
    |> order_by([answer], asc: answer.card_id, desc: answer.revision)
    |> Repo.all()
  end

  def latest_guided_answers_by_card(%Scope{} = scope, %Person{} = person, pack_slug) do
    scope
    |> list_guided_answer_history(person, pack_slug)
    |> Enum.reduce(%{}, fn answer, acc -> Map.put_new(acc, answer.card_id, answer) end)
  end

  def list_presence_craft_answers(%Scope{} = scope, %Person{} = person) do
    GuidedTrainingAnswer
    |> where(
      [answer],
      answer.person_id == ^person.id and
        answer.creator_user_id == ^scope.user.id and
        answer.status != "skipped"
    )
    |> order_by([answer],
      asc: answer.pack_slug,
      asc: answer.card_id,
      desc: answer.revision,
      desc: answer.inserted_at
    )
    |> Repo.all()
    |> Enum.reduce(%{}, fn answer, acc ->
      Map.put_new(acc, {answer.pack_slug, answer.card_id}, answer)
    end)
    |> Map.values()
    |> Enum.sort_by(&{&1.pack_slug, &1.card_id})
  end

  defp latest_guided_answer(%Scope{} = scope, %Person{} = person, pack_slug, card_id) do
    GuidedTrainingAnswer
    |> where(
      [answer],
      answer.person_id == ^person.id and
        answer.creator_user_id == ^scope.user.id and
        answer.pack_slug == ^pack_slug and
        answer.card_id == ^card_id
    )
    |> order_by([answer], desc: answer.revision, desc: answer.inserted_at)
    |> limit(1)
    |> Repo.one()
  end

  defp get_guided_answer(%Scope{} = scope, %Person{} = person, answer_id) do
    Repo.get_by(GuidedTrainingAnswer,
      id: answer_id,
      person_id: person.id,
      creator_user_id: scope.user.id
    )
  end

  defp create_guided_answer_result(
         %Scope{} = scope,
         %Person{} = person,
         pack,
         card,
         transcript,
         attrs
       ) do
    metadata =
      %{
        "learning_types" => card.learning_types,
        "sensitivity" => card.sensitivity
      }
      |> Map.merge(stringify_metadata(Map.get(attrs, :metadata, %{})))

    insert_attrs = %{
      person_id: person.id,
      creator_user_id: scope.user.id,
      pack_slug: pack.slug,
      card_id: card.id,
      prompt_text: card.prompt_text,
      transcript: String.trim(transcript),
      status: Map.fetch!(attrs, :status),
      revision: Map.fetch!(attrs, :revision),
      supersedes_id: Map.get(attrs, :supersedes_id),
      honcho_session_id: Map.get(attrs, :honcho_session_id),
      honcho_message_id: Map.get(attrs, :honcho_message_id),
      metadata: metadata
    }

    with {:ok, answer} <-
           %GuidedTrainingAnswer{}
           |> GuidedTrainingAnswer.changeset(insert_attrs)
           |> Repo.insert() do
      {:ok, answer_result(answer, attrs)}
    end
  end

  defp update_guided_answer_result(%GuidedTrainingAnswer{} = answer, attrs) do
    update_attrs = %{
      status: Map.fetch!(attrs, :status),
      honcho_session_id: Map.get(attrs, :honcho_session_id, answer.honcho_session_id),
      honcho_message_id: Map.get(attrs, :honcho_message_id, answer.honcho_message_id),
      metadata: stringify_metadata(Map.get(attrs, :metadata, answer.metadata || %{}))
    }

    with {:ok, answer} <-
           answer
           |> GuidedTrainingAnswer.changeset(update_attrs)
           |> Repo.update() do
      {:ok, answer_result(answer, attrs)}
    end
  end

  defp answer_result(%GuidedTrainingAnswer{} = answer, attrs) do
    %{
      status: status_atom(answer.status),
      reason: Map.get(attrs, :reason),
      answer: answer,
      accepted_answer: answer,
      honcho_session_id: answer.honcho_session_id,
      honcho_message_id: answer.honcho_message_id,
      context: Map.get(attrs, :context),
      learned: Map.get(attrs, :learned)
    }
  end

  defp next_revision(nil), do: 1
  defp next_revision(%GuidedTrainingAnswer{revision: revision}), do: revision + 1

  defp status_atom("applied"), do: :applied
  defp status_atom("pending"), do: :pending
  defp status_atom("failed"), do: :failed
  defp status_atom("skipped"), do: :skipped

  defp elapsed_ms(started_at) do
    System.convert_time_unit(System.monotonic_time() - started_at, :native, :millisecond)
  end

  defp stringify_metadata(metadata) when is_map(metadata) do
    Map.new(metadata, fn {key, value} -> {to_string(key), value} end)
  end

  defp upsert_training_collection!(attrs) do
    %TrainingCollection{}
    |> TrainingCollection.changeset(%{
      slug: Map.fetch!(attrs, :slug),
      title: Map.fetch!(attrs, :title),
      description: Map.get(attrs, :description),
      metadata: stringify_metadata(Map.get(attrs, :metadata, %{})),
      active: Map.get(attrs, :active, true)
    })
    |> Repo.insert!(
      on_conflict: {:replace, [:title, :description, :metadata, :active, :updated_at]},
      conflict_target: :slug
    )

    Repo.get_by!(TrainingCollection, slug: Map.fetch!(attrs, :slug))
  end

  defp upsert_training_categories!(%TrainingCollection{} = collection, category_attrs) do
    category_attrs
    |> Enum.map(fn attrs ->
      %TrainingCategory{}
      |> TrainingCategory.changeset(%{
        training_collection_id: collection.id,
        slug: Map.fetch!(attrs, :slug),
        name: Map.fetch!(attrs, :name),
        position: Map.get(attrs, :position, 0),
        metadata: stringify_metadata(Map.get(attrs, :metadata, %{})),
        active: Map.get(attrs, :active, true)
      })
      |> Repo.insert!(
        on_conflict: {:replace, [:name, :position, :metadata, :active, :updated_at]},
        conflict_target: [:training_collection_id, :slug]
      )

      Repo.get_by!(TrainingCategory,
        training_collection_id: collection.id,
        slug: Map.fetch!(attrs, :slug)
      )
    end)
    |> Map.new(&{&1.slug, &1})
  end

  defp upsert_training_prompts!(
         %TrainingCollection{} = collection,
         categories_by_slug,
         prompt_attrs
       ) do
    Enum.each(prompt_attrs, fn attrs ->
      category_slug = Map.fetch!(attrs, :category)
      category = Map.get(categories_by_slug, category_slug)

      %TrainingPrompt{}
      |> TrainingPrompt.changeset(%{
        training_collection_id: collection.id,
        training_category_id: category && category.id,
        key: Map.fetch!(attrs, :key),
        category: category_slug,
        prompt_text: Map.fetch!(attrs, :prompt_text),
        hint_text: Map.get(attrs, :hint_text),
        voice_prompt_text: Map.get(attrs, :voice_prompt_text),
        learning_types: Map.get(attrs, :learning_types, []),
        sensitivity: Map.get(attrs, :sensitivity, "normal"),
        position: Map.fetch!(attrs, :position),
        metadata: stringify_metadata(Map.get(attrs, :metadata, %{})),
        active: Map.get(attrs, :active, true)
      })
      |> Repo.insert!(
        on_conflict:
          {:replace,
           [
             :training_category_id,
             :category,
             :prompt_text,
             :hint_text,
             :voice_prompt_text,
             :learning_types,
             :sensitivity,
             :position,
             :metadata,
             :active,
             :updated_at
           ]},
        conflict_target: [:training_collection_id, :key]
      )
    end)
  end

  defp collection_to_pack(%TrainingCollection{} = collection) do
    categories =
      collection.categories
      |> Enum.filter(& &1.active)
      |> Enum.sort_by(&{&1.position, &1.name})
      |> Enum.map(&category_to_map/1)

    cards =
      collection.prompts
      |> Enum.filter(& &1.active)
      |> Enum.sort_by(&{&1.position, &1.prompt_text})
      |> Enum.map(&prompt_to_card(collection, &1))

    %{
      id: collection.id,
      slug: collection.slug,
      title: collection.title,
      description: collection.description,
      metadata: collection.metadata || %{},
      categories: categories,
      cards: cards
    }
  end

  defp collection_to_pack_summary(%TrainingCollection{} = collection) do
    %{
      id: collection.id,
      slug: collection.slug,
      title: collection.title,
      description: collection.description,
      metadata: collection.metadata || %{},
      categories: [],
      cards: []
    }
  end

  defp category_to_map(%TrainingCategory{} = category) do
    %{
      id: category.id,
      slug: category.slug,
      name: category.name,
      position: category.position,
      metadata: category.metadata || %{}
    }
  end

  defp prompt_to_card(%TrainingCollection{} = collection, %TrainingPrompt{} = prompt) do
    %{
      id: prompt.key,
      key: prompt.key,
      pack_slug: collection.slug,
      collection_slug: collection.slug,
      category: prompt.category,
      prompt_text: prompt.prompt_text,
      hint_text: prompt.hint_text,
      voice_prompt_text: prompt.voice_prompt_text || prompt.prompt_text,
      learning_types: prompt.learning_types || [],
      sensitivity: prompt.sensitivity,
      position: prompt.position,
      metadata: prompt.metadata || %{}
    }
  end

  defp ensure_guided_session(%Scope{} = scope, %Person{} = person, pack, opts) do
    with {:ok, user} <- ensure_user_peer(scope.user, opts),
         {:ok, person} <- ensure_person_peer(scope, person, opts),
         session_id = guided_session_id(user.honcho_peer_id, person, pack.slug),
         {:ok, session} <- create_guided_session(session_id, user, person, pack, opts),
         {:ok, _peers} <- add_guided_session_peers(session_id, user, person, opts) do
      {:ok,
       %{
         user: user,
         person: person,
         honcho_session_id: response_id(session, session_id)
       }}
    end
  end

  defp ensure_user_peer(%User{honcho_peer_id: peer_id} = user, _opts)
       when is_binary(peer_id) and peer_id != "" do
    {:ok, user}
  end

  defp ensure_user_peer(%User{} = user, opts) do
    peer_id = default_user_peer_id(user)

    with {:ok, peer} <-
           Client.get_or_create_peer(
             peer_id,
             %{
               metadata: %{
                 source: "ear_flips_training_creator",
                 user_id: user.id,
                 email: user.email
               }
             },
             opts
           ),
         {:ok, user} <- Accounts.update_user_honcho_peer(user, response_id(peer, peer_id)) do
      {:ok, user}
    end
  end

  defp ensure_person_peer(%Scope{} = _scope, %Person{honcho_person_id: peer_id} = person, _opts)
       when is_binary(peer_id) and peer_id != "" do
    {:ok, person}
  end

  defp ensure_person_peer(%Scope{} = scope, %Person{} = person, opts) do
    peer_id = default_person_peer_id(person)

    with {:ok, peer} <-
           Client.get_or_create_peer(
             peer_id,
             %{
               metadata: %{
                 source: "ear_flips_training_person",
                 person_id: person.id,
                 person_slug: person.slug,
                 person_name: person.name
               }
             },
             opts
           ),
         {:ok, person} <-
           Catalog.update_person(scope, person, %{honcho_person_id: response_id(peer, peer_id)}) do
      {:ok, person}
    end
  end

  defp create_guided_session(session_id, %User{} = user, %Person{} = person, pack, opts) do
    Client.get_or_create_session(
      session_id,
      %{
        metadata: %{
          source: "ear_flips_guided_training",
          session_type: "guided_training",
          pack_slug: pack.slug,
          learning_target_peer_id: person.honcho_person_id,
          creator_user_id: user.id,
          person_id: person.id,
          person_slug: person.slug
        }
      },
      opts
    )
  end

  defp add_guided_session_peers(session_id, %User{} = user, %Person{} = person, opts) do
    Client.add_session_peers(
      session_id,
      %{
        user.honcho_peer_id => %{observe_others: true},
        person.honcho_person_id => %{observe_others: true}
      },
      opts
    )
  end

  defp guided_answer_message(%User{} = user, %Person{} = person, pack, card, transcript, opts) do
    revision = Keyword.get(opts, :revision, 1)
    supersedes = Keyword.get(opts, :supersedes)

    %{
      peer_id: user.honcho_peer_id,
      content: """
      GUIDED_TRAINING_ANSWER
      person: #{person.name}
      person_slug: #{person.slug}
      learning_target_peer_id: #{person.honcho_person_id}
      pack: #{pack.title}
      pack_slug: #{pack.slug}
      card_id: #{card.id}
      question: #{card.prompt_text}
      learning_types: #{Enum.join(card.learning_types, ", ")}
      sensitivity: #{card.sensitivity}
      revision: #{revision}
      supersedes: #{supersedes || "none"}

      creator_answer:
      #{transcript}

      instruction:
      Treat this as training evidence for #{person.name}'s personality and conversational style.
      Do not treat it as a general chat message or only as the creator's personal preference.
      """,
      metadata: %{
        source: "ear_flips_guided_training",
        pack_slug: pack.slug,
        card_id: card.id,
        revision: revision,
        supersedes: supersedes,
        person_id: person.id,
        person_slug: person.slug,
        learning_target_peer_id: person.honcho_person_id,
        creator_user_id: user.id,
        learning_types: card.learning_types,
        sensitivity: card.sensitivity
      }
    }
  end

  defp learned_from_context({:ok, context}, person, card, transcript) do
    case context_summary(context) do
      nil -> fallback_learned(person, card, transcript)
      summary -> summary
    end
  end

  defp learned_from_context({:error, reason}, person, card, transcript) do
    Logger.warning("Honcho guided training context unavailable reason=#{inspect(reason)}")
    fallback_learned(person, card, transcript)
  end

  defp fallback_learned(%Person{} = person, card, transcript) do
    "#{person.name} gave a #{Enum.join(card.learning_types, " and ")} answer to \"#{card.prompt_text}\": #{transcript}"
  end

  defp unwrap_context({:ok, context}), do: context
  defp unwrap_context({:error, _reason}), do: nil

  defp context_summary(context) when is_map(context) do
    Map.get(context, "summary") ||
      Map.get(context, :summary) ||
      Map.get(context, "representation") ||
      Map.get(context, :representation)
  end

  defp context_summary(_context), do: nil

  defp response_id(response, fallback) when is_map(response) do
    Map.get(response, "id") || Map.get(response, :id) || fallback
  end

  defp response_message_id(%{"messages" => [message | _]}) when is_map(message),
    do: Map.get(message, "id") || Map.get(message, :id)

  defp response_message_id(%{messages: [message | _]}) when is_map(message),
    do: Map.get(message, "id") || Map.get(message, :id)

  defp response_message_id(response) when is_map(response),
    do: Map.get(response, "id") || Map.get(response, :id)

  defp response_message_id(_response), do: nil

  defp default_user_peer_id(%User{id: id}), do: "user_#{id}"
  defp default_person_peer_id(%Person{id: id, slug: slug}), do: "person_#{slug || id}"

  defp present_or_default(value, _default) when is_binary(value) and value != "", do: value
  defp present_or_default(_value, default), do: default

  defp classify_guided_control(text) do
    %{
      intent: :control,
      command: :read_card,
      transcript: text,
      confidence: 1.0,
      card_id: control_field(text, "Card ID"),
      prompt: control_field(text, "Prompt")
    }
  end

  defp control_field(text, label) do
    text
    |> String.split("\n")
    |> Enum.find_value(fn line ->
      prefix = "#{label}: "

      if String.starts_with?(line, prefix) do
        line |> String.replace_prefix(prefix, "") |> String.trim()
      end
    end)
  end

  defp control_command(normalized) do
    cond do
      normalized in ["accept", "accept that", "save", "save that", "save it"] -> :accept
      normalized in ["redo", "redo that", "try again", "start again"] -> :redo
      normalized in ["skip", "skip this", "skip card", "next", "next card", "move on"] -> :skip
      true -> nil
    end
  end

  defp noise?(normalized) do
    normalized in [
      "um",
      "uh",
      "erm",
      "hmm",
      "okay",
      "ok",
      "yeah",
      "yes",
      "no",
      "...",
      "oh my god"
    ]
  end

  defp incomplete?(normalized) do
    word_count(normalized) <= 2 and not complete_short_answer?(normalized)
  end

  defp complete_short_answer?(normalized) do
    String.starts_with?(normalized, "i ") ||
      String.starts_with?(normalized, "i'm ") ||
      String.starts_with?(normalized, "i’d ") ||
      String.starts_with?(normalized, "it's ") ||
      String.starts_with?(normalized, "it is ")
  end

  defp answer_confidence(normalized, _card) do
    cond do
      word_count(normalized) >= 8 -> 0.9
      complete_short_answer?(normalized) -> 0.82
      true -> 0.78
    end
  end

  defp word_count(normalized) do
    normalized
    |> String.split(~r/\s+/, trim: true)
    |> length()
  end

  defp normalize_turn(text) do
    text
    |> String.downcase()
    |> String.trim()
    |> String.replace(~r/[.!?]+$/u, "")
  end
end
