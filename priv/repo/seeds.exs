# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     EarFlips.Repo.insert!(%EarFlips.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

defmodule EarFlips.Seeds do
  alias EarFlips.Catalog.Person
  alias EarFlips.Accounts.User
  alias EarFlips.Catalog.PersonAuthorization
  alias EarFlips.Repo
  alias EarFlips.Training
  alias EarFlips.Training.ContentImporter
  alias EarFlips.Training.TrainingCollection

  def seed_person!(attrs) do
    Repo.insert!(
      struct(Person, attrs),
      on_conflict:
        {:replace,
         [
           :name,
           :role,
           :bio,
           :honcho_person_id,
           :voice_id,
           :speech_engine_id,
           :metadata,
           :active,
           :updated_at
         ]},
      conflict_target: :slug
    )

    Repo.get_by!(Person, slug: attrs.slug)
  end

  def seed_user!(email, password, role) do
    case Repo.get_by(User, email: email) do
      nil ->
        %User{}
        |> User.email_changeset(%{email: email})
        |> User.password_changeset(%{password: password})
        |> User.confirm_changeset()
        |> User.role_changeset(%{role: role})
        |> Repo.insert!()

      %User{} = user ->
        user
        |> User.password_changeset(%{password: password})
        |> User.confirm_changeset()
        |> User.role_changeset(%{role: role})
        |> Repo.update!()
    end
  end

  def grant_owner!(user, person) do
    %PersonAuthorization{}
    |> PersonAuthorization.changeset(%{
      user_id: user.id,
      person_id: person.id,
      role: "owner"
    })
    |> Repo.insert!(on_conflict: :nothing, conflict_target: [:user_id, :person_id])
  end

  def deactivate_training_collection!(slug) do
    case Repo.get_by(TrainingCollection, slug: slug) do
      nil ->
        :ok

      %TrainingCollection{} = collection ->
        collection
        |> TrainingCollection.changeset(%{active: false})
        |> Repo.update!()

        :ok
    end
  end

  def seed_training_content! do
    Training.ensure_default_training_content!()

    ContentImporter.import_csv!(
      Path.expand("../training_content/master_pack.csv", __DIR__),
      slug: "master_pack",
      title: "Master Pack",
      description: "Imported question library from the original master pack CSV.",
      learning_types: ["personality", "style"],
      metadata: %{"source_name" => "master_pack"}
    )

    ContentImporter.import_csv!(
      Path.expand("../training_content/presence_big_five.csv", __DIR__),
      slug: "presence_big_five",
      title: "Presence: The Big Five",
      description:
        "Twenty compact prompts for approximating a Presence profile across the Big Five personality domains.",
      learning_types: ["presence", "personality"],
      key_overrides: %{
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
      },
      metadata: %{
        "source_name" => "presence_big_five",
        "framework" => "big_five",
        "scale" => "1_to_7"
      }
    )

    ContentImporter.import_csv!(
      Path.expand("../training_content/presence_communication_style.csv", __DIR__),
      slug: "presence_communication_style",
      title: "Presence: Communication Style",
      description:
        "Twenty observational prompts for capturing how someone explains, answers, repairs, supports, disagrees, and uses humor.",
      learning_types: ["presence", "style", "communication"],
      key_overrides: %{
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
      },
      metadata: %{
        "source_name" => "presence_communication_style",
        "framework" => "observational_communication_style",
        "includes_humor" => true
      }
    )

    ContentImporter.import_csv!(
      Path.expand("../training_content/presence_values_social_views.csv", __DIR__),
      slug: "presence_values_social_views",
      title: "Presence: Values and Social Views",
      description:
        "Twenty scenario prompts for observing someone's moral priorities, social instincts, and public-world values.",
      learning_types: ["presence", "values", "social_views"],
      key_overrides: %{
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
        "What should society owe to people who cannot work?" =>
          "values_responsibility_cannot_work",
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
        "What is the fairest way to tax wealth and high incomes?" =>
          "values_big_topics_tax_wealth",
        "What should policing and criminal justice prioritize: punishment, deterrence, rehabilitation, protection, or something else?" =>
          "values_big_topics_criminal_justice",
        "What role should religion have in government and public policy?" =>
          "values_big_topics_religion_government",
        "How much should people be expected to change their lives because of climate change?" =>
          "values_big_topics_climate_change",
        "How should society respond if AI and automation make many jobs unnecessary?" =>
          "values_big_topics_ai_automation"
      },
      metadata: %{
        "source_name" => "presence_values_social_views",
        "framework" => "observational_values_social_views",
        "research_basis" => "moral_foundations_schwartz_values"
      }
    )

    deactivate_training_collection!("values_and_social_views")
  end
end

EarFlips.Seeds.seed_training_content!()

abi_name = System.get_env("SEED_ABI_NAME", "Abi")
abi_slug = System.get_env("SEED_ABI_SLUG", "abi")
abi_voice_id = System.get_env("SEED_ABI_VOICE_ID", "PIGsltMj3gFMR34aFDI3")

abi =
  EarFlips.Seeds.seed_person!(%{
    name: abi_name,
    slug: abi_slug,
    role: "seed_person",
    bio: "Seed personality for the Earflips authoring MVP.",
    honcho_person_id: System.get_env("SEED_ABI_HONCHO_PERSON_ID"),
    voice_id: abi_voice_id,
    metadata: %{"source" => "seed"},
    active: true
  })

dan =
  EarFlips.Seeds.seed_person!(%{
    name: System.get_env("SEED_DAN_NAME", "Dan"),
    slug: System.get_env("SEED_DAN_SLUG", "dan"),
    role: "training_sandbox",
    bio:
      "Training sandbox personality for Dan. Used to test guided voice training packs, personality learning, conversational style capture, and Honcho memory flows before applying them to Abi.",
    honcho_person_id: System.get_env("SEED_DAN_HONCHO_PERSON_ID", "ear_flips_person_dan"),
    voice_id: System.get_env("SEED_DAN_VOICE_ID"),
    speech_engine_id: System.get_env("SEED_DAN_SPEECH_ENGINE_ID"),
    metadata: %{
      "source" => "seed",
      "purpose" => "guided_training_sandbox",
      "training_target" => true
    },
    active: true
  })

case {System.get_env("SEED_SUPER_ADMIN_EMAIL"), System.get_env("SEED_SUPER_ADMIN_PASSWORD")} do
  {email, password}
  when is_binary(email) and email != "" and is_binary(password) and password != "" ->
    EarFlips.Seeds.seed_user!(email, password, "super_admin")

    IO.puts("Seeded super admin #{email}; super admins access all people through scope.")

  _ ->
    IO.puts(
      "Skipping super admin seed: set SEED_SUPER_ADMIN_EMAIL and SEED_SUPER_ADMIN_PASSWORD."
    )
end

case {System.get_env("SEED_ABI_ADMIN_EMAIL"), System.get_env("SEED_ABI_ADMIN_PASSWORD")} do
  {email, password}
  when is_binary(email) and email != "" and is_binary(password) and password != "" ->
    user = EarFlips.Seeds.seed_user!(email, password, "user")

    EarFlips.Seeds.grant_owner!(user, abi)

    IO.puts("Seeded Abi admin #{email} with owner access to #{abi.name}.")

  _ ->
    IO.puts("Skipping Abi admin seed: set SEED_ABI_ADMIN_EMAIL and SEED_ABI_ADMIN_PASSWORD.")
end

case {System.get_env("SEED_DAN_ADMIN_EMAIL"), System.get_env("SEED_DAN_ADMIN_PASSWORD")} do
  {email, password}
  when is_binary(email) and email != "" and is_binary(password) and password != "" ->
    user = EarFlips.Seeds.seed_user!(email, password, "user")

    EarFlips.Seeds.grant_owner!(user, dan)

    IO.puts("Seeded Dan admin #{email} with owner access to #{dan.name}.")

  _ ->
    IO.puts("Skipping Dan admin seed: set SEED_DAN_ADMIN_EMAIL and SEED_DAN_ADMIN_PASSWORD.")
end
