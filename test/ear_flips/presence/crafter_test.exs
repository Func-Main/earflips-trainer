defmodule EarFlips.Presence.CrafterTest do
  use EarFlips.DataCase, async: false

  import EarFlips.AccountsFixtures
  import EarFlips.CatalogFixtures

  alias EarFlips.Presence.Crafter
  alias EarFlips.Training

  setup do
    original_openai_config = Application.get_env(:ear_flips, EarFlips.OpenAI)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.OpenAI, original_openai_config)
    end)
  end

  test "craft/3 builds a presence profile from guided training answers" do
    scope = user_scope_fixture()

    person =
      person_fixture(scope, %{
        name: "Dan",
        role: "training_sandbox",
        bio: "Warm and direct.",
        presence: "## Existing\nAlready values plain speech.",
        honcho_person_id: "ear_flips_person_dan"
      })

    assert {:ok, _result} =
             Training.accept_guided_answer(
               scope,
               person,
               "presence_values_social_views",
               "values_big_topics_homosexuality",
               "I bloody love them. People are people. Love who you love."
             )

    generator = fn model, messages, opts ->
      [system_message, user_message] = messages

      assert model == "openai:gpt-5.5"
      assert opts[:max_tokens] == 1_800
      assert opts[:reasoning_effort] == :medium
      assert system_message.content =~ "Presence Crafter"
      assert system_message.content =~ "Output only the Presence profile"
      assert system_message.content =~ "Preserve bluntness, compactness, dryness"
      assert system_message.content =~ "Do not smooth the person into a generically warm"
      assert system_message.content =~ "Do not invent favorites"
      assert user_message.content =~ "Existing presence:"
      assert user_message.content =~ "Already values plain speech"

      assert user_message.content =~
               "What are your views on homosexuality and same-sex relationships?"

      assert user_message.content =~ "I bloody love them"

      {:ok, "```markdown\n# Presence\n## Essence\nPlainspoken, warm, and affirming.\n```"}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      generator: generator
    )

    assert {:ok, presence} = Crafter.craft(scope, person)
    assert presence == "# Presence\n## Essence\nPlainspoken, warm, and affirming."
  end

  test "craft/3 uses the presence token budget over the global OpenAI default" do
    scope = user_scope_fixture()
    person = person_fixture(scope, %{name: "Dan"})

    assert {:ok, _result} =
             Training.accept_guided_answer(
               scope,
               person,
               "presence_communication_style",
               "communication_concise_summary",
               "I tend to be direct and compact."
             )

    generator = fn _model, _messages, opts ->
      assert opts[:max_tokens] == 1_800
      {:ok, "# Presence\n## Essence\nDirect and compact."}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      max_tokens: "320",
      generator: generator
    )

    assert {:ok, presence} = Crafter.craft(scope, person)
    assert presence =~ "Direct and compact"
  end

  test "craft/3 returns an error without training answers" do
    scope = user_scope_fixture()
    person = person_fixture(scope, %{name: "Dan"})

    assert {:error, :no_training_answers} = Crafter.craft(scope, person)
  end

  test "normalize_presence/1 removes leading heading indentation" do
    assert Crafter.normalize_presence("   # Presence\n## Essence\n  Text") ==
             "# Presence\n## Essence\n  Text"
  end
end
