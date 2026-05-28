defmodule EarFlipsWeb.AdminLive.PersonTrainingTest do
  use EarFlipsWeb.ConnCase

  import Phoenix.LiveViewTest
  import EarFlips.AccountsFixtures
  import EarFlips.CatalogFixtures

  alias EarFlips.Training
  alias EarFlips.Training.ContentImporter

  @pack_slug "master_pack"
  @pack_total 50

  test "super admin can open Dan guided training without person authorization", %{conn: conn} do
    owner_scope = user_scope_fixture()

    person =
      person_fixture(owner_scope, %{
        name: "Dan",
        slug: "dan",
        honcho_person_id: "ear_flips_person_dan"
      })

    super_admin_scope = super_admin_scope_fixture()

    {:ok, lv, _html} =
      open_training(conn, super_admin_scope.user, ~p"/people/#{person.slug}/train")

    assert has_element?(lv, "#person-training")
    assert has_element?(lv, "#training-card-player")

    assert has_element?(
             lv,
             "#training-card-prompt",
             "If you could get rid of one bit of emotional baggage"
           )

    assert has_element?(lv, "#training-progress", "1 / #{@pack_total}")
    assert has_element?(lv, "#training-queue-controls")
    assert has_element?(lv, "#training-queue-mode-select option[selected][value='unanswered']")
    assert has_element?(lv, "form[id^='training-answer-form-']")
    assert has_element?(lv, "#guided-training-session[phx-hook='GuidedTrainingSession']")
    assert has_element?(lv, "#guided-training-copy-log")
    assert has_element?(lv, "#guided-training-start")
    assert has_element?(lv, "#guided-training-end")
    assert has_element?(lv, "#training-accept")
    assert has_element?(lv, "#training-redo")
    assert has_element?(lv, "#training-skip")
    assert has_element?(lv, "#training-prompt-playlist")
    assert has_element?(lv, "#training-prompt-playlist", "Prompt playlist")
  end

  test "accept is disabled until an answer is captured", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")
    card = default_card(0)

    assert has_element?(lv, "#training-accept[disabled]")

    lv
    |> form("#training-answer-form-#{card.id}-0", %{
      "answer" => %{"transcript" => "People are people."}
    })
    |> render_change()

    refute has_element?(lv, "#training-accept[disabled]")

    lv |> element("#training-redo") |> render_click()

    assert has_element?(lv, "#training-accept[disabled]")
  end

  test "accept keeps answer pending without Honcho config and advances", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")
    first_card = default_card(0)
    second_card = default_card(1)

    lv
    |> form("#training-answer-form-#{first_card.id}-0", %{
      "answer" => %{"transcript" => "I bloody love them. People are people."}
    })
    |> render_submit()

    assert has_element?(lv, "#training-progress", "1 / #{@pack_total - 1}")
    assert has_element?(lv, "#training-answer-form-#{second_card.id}-1 textarea", "")
    assert has_element?(lv, "#training-history-#{second_card.id}[aria-current='true']")
    assert has_element?(lv, "#training-current-result", "Pending Honcho sync.")
    assert has_element?(lv, "#training-history-#{first_card.id}", "Revision 1")
    assert has_element?(lv, "#training-history-#{first_card.id}", "Pending")
  end

  test "playlist can jump directly to a specific prompt", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})
    target_card = default_card(2)

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    lv |> element("#training-history-#{target_card.id}") |> render_click()
    render_async(lv)

    assert has_element?(lv, "#training-history-#{target_card.id}")
    assert has_element?(lv, "#training-history-#{target_card.id}[aria-current='true']")
    assert has_element?(lv, "#training-card-prompt", target_card.prompt_text)
    assert has_element?(lv, "#training-progress", "3 / #{@pack_total}")
    assert has_element?(lv, "#training-queue-mode-select option[selected][value='all']")
  end

  test "voice state controls start and end button availability", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    assert has_element?(lv, "#guided-training-start:not([disabled])")
    assert has_element?(lv, "#guided-training-end[disabled]")

    render_hook(lv, "voice_state", %{"state" => "connected"})

    assert has_element?(lv, "#guided-training-start[disabled]")
    assert has_element?(lv, "#guided-training-end:not([disabled])")

    render_hook(lv, "voice_state", %{"state" => "ready"})

    assert has_element?(lv, "#guided-training-start:not([disabled])")
    assert has_element?(lv, "#guided-training-end[disabled]")
  end

  test "selecting a card during voice reads the selected active card", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})
    target_card = default_card(2)

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    render_hook(lv, "voice_state", %{"state" => "connected"})
    lv |> element("#training-history-#{target_card.id}") |> render_click()

    target_card_id = target_card.id
    target_prompt = target_card.voice_prompt_text

    assert_push_event(lv, "guided_training:read_card", %{
      card_id: ^target_card_id,
      prompt: ^target_prompt,
      pack_slug: @pack_slug,
      honcho_session_id: _
    })
  end

  test "accepted answer history survives a remount", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")
    first_card = default_card(0)

    lv
    |> form("#training-answer-form-#{first_card.id}-0", %{
      "answer" => %{"transcript" => "I bloody love them. People are people."}
    })
    |> render_submit()

    {:ok, remounted, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    assert has_element?(
             remounted,
             "#training-history-#{first_card.id}",
             "I bloody love them. People are people."
           )

    assert has_element?(remounted, "#training-history-#{first_card.id}", "Revision 1")
    assert has_element?(remounted, "#training-history-#{first_card.id}", "Pending")
  end

  test "accepting the final card completes the pack", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    pack = default_pack()
    last_card = List.last(pack.cards)

    skip_current_cards(lv, @pack_total - 1)

    lv
    |> form("#training-answer-form-#{last_card.id}-#{@pack_total - 1}", %{
      "answer" => %{"transcript" => "Kindness means being generous in public."}
    })
    |> render_submit()

    assert has_element?(lv, "#training-complete")
    assert has_element?(lv, "#training-card-prompt", "Training queue complete")
    refute has_element?(lv, "form[id^='training-answer-form-']")
  end

  test "redo clears transcript and skip advances", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    lv |> element("#training-redo") |> render_click()
    assert has_element?(lv, "#training-progress", "1 / #{@pack_total}")

    lv |> element("#training-skip") |> render_click()
    assert has_element?(lv, "#training-progress", "1 / #{@pack_total - 1}")
    assert has_element?(lv, "#training-current-result", "Skipped")
    assert has_element?(lv, "#training-history-#{default_card(0).id}", "Skipped")
  end

  test "skip records durable local state", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    lv |> element("#training-skip") |> render_click()

    first_card = default_card(0)
    first_card_id = first_card.id

    assert %{^first_card_id => answer} =
             Training.latest_guided_answers_by_card(scope, person, @pack_slug)

    assert answer.status == "skipped"
    assert answer.revision == 1
  end

  test "finishing the final card shows completion instead of repeating it", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    skip_current_cards(lv, @pack_total - 1)

    assert has_element?(
             lv,
             "#training-card-prompt",
             "Would you describe yourself as a nonconformist to mainstream society?"
           )

    lv |> element("#training-skip") |> render_click()

    assert has_element?(lv, "#training-complete")
    assert has_element?(lv, "#training-card-prompt", "Training queue complete")
    assert has_element?(lv, "#training-progress", "0 / #{@pack_total}")
    refute has_element?(lv, "form[id^='training-answer-form-']")
    assert has_element?(lv, "#guided-training-start[disabled]")
  end

  test "remounting a fully recorded pack opens completed", %{conn: conn} do
    user = user_fixture()
    scope = user_scope_fixture(user)
    person = person_fixture(scope, %{name: "Dan", slug: "dan"})

    default_pack().cards
    |> Enum.each(fn card ->
      assert {:ok, _result} =
               Training.skip_guided_card(scope, person, @pack_slug, card.id)
    end)

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    assert has_element?(lv, "#training-complete")
    refute has_element?(lv, "form[id^='training-answer-form-']")
  end

  test "voice transcript populates current answer form", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    render_hook(lv, "voice_transcript", %{"transcript" => "People are people."})

    assert has_element?(
             lv,
             "#training-answer-form-#{default_card(0).id}-1 textarea",
             "People are people."
           )

    assert has_element?(lv, "#training-current-result", "Answer captured.")
  end

  test "voice transcript fragments accumulate on the current card", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    render_hook(lv, "voice_transcript", %{"transcript" => "I was cycling through central London."})

    render_hook(lv, "voice_transcript", %{
      "transcript" => "And I saw the sunset bounce off all the buildings. It felt harmonious."
    })

    assert has_element?(
             lv,
             "#training-answer-form-#{default_card(0).id}-2 textarea",
             "I was cycling through central London. And I saw the sunset bounce off all the buildings. It felt harmonious."
           )
  end

  test "voice accept writes captured transcript and advances", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    render_hook(lv, "voice_transcript", %{
      "transcript" => "I bloody love them. People are people."
    })

    render_hook(lv, "voice_control", %{"command" => "accept"})

    assert has_element?(lv, "#training-progress", "1 / #{@pack_total - 1}")
    assert has_element?(lv, "#training-current-result", "Pending Honcho sync.")
  end

  test "collection category and queue controls focus imported training content", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})
    import_master_pack!()

    {:ok, lv, _html} =
      open_training(conn, user, ~p"/people/#{person.slug}/train/master_pack?category=work_money")

    assert has_element?(
             lv,
             "#training-collection-master_pack[aria-current='page']",
             "Master Pack"
           )

    assert has_element?(lv, "#training-category-select option[selected][value='work_money']")
    assert has_element?(lv, "#training-queue-mode-select option[selected][value='unanswered']")
    assert has_element?(lv, "#training-progress", "1 / 8")
    assert has_element?(lv, "#training-card-prompt", "How much rejection")

    lv
    |> form("#training-category-form", %{
      "training_category" => %{"category" => "creative_minds"}
    })
    |> render_change()

    assert_patch(lv, ~p"/people/#{person.slug}/train/master_pack?category=creative_minds")
    render_async(lv)
    assert has_element?(lv, "#training-category-select option[selected][value='creative_minds']")
    assert has_element?(lv, "#training-progress", "1 / 5")

    lv |> element("#training-skip") |> render_click()

    assert has_element?(lv, "#training-progress", "1 / 4")
    assert has_element?(lv, "#training-current-result", "Skipped")
  end

  test "needs retry queue shows pending accepted prompts", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")
    first_card = default_card(0)

    lv
    |> form("#training-answer-form-#{first_card.id}-0", %{
      "answer" => %{"transcript" => "People are people."}
    })
    |> render_submit()

    lv
    |> form("#training-queue-mode-form", %{
      "training_queue" => %{"queue" => "needs_retry"}
    })
    |> render_change()

    assert_patch(lv, ~p"/people/#{person.slug}/train/#{@pack_slug}?queue=needs_retry")
    render_async(lv)
    assert has_element?(lv, "#training-progress", "1 / 1")
    assert has_element?(lv, "#training-card-prompt", first_card.prompt_text)
    assert has_element?(lv, "#training-history-#{first_card.id}", "Pending")
  end

  test "voice filler does not populate transcript", %{conn: conn} do
    user = user_fixture()
    person = person_fixture(user_scope_fixture(user), %{name: "Dan", slug: "dan"})

    {:ok, lv, _html} = open_training(conn, user, ~p"/people/#{person.slug}/train")

    render_hook(lv, "voice_transcript", %{"transcript" => "Oh my God."})

    assert has_element?(lv, "#training-answer-form-#{default_card(0).id}-0 textarea", "")
    assert has_element?(lv, "#training-current-result", "Ignoring filler.")
  end

  test "tester access redirects away from guided training", %{conn: conn} do
    owner = user_fixture()
    tester = user_fixture()
    person = person_fixture(user_scope_fixture(owner), %{name: "Dan", slug: "dan"})
    {:ok, _authorization} = EarFlips.Catalog.authorize_person(person, tester.id, "tester")

    assert {:error, {:live_redirect, %{to: path}}} =
             conn
             |> log_in_user(tester)
             |> live(~p"/people/#{person.slug}/train")

    assert path == ~p"/people/#{person.id}"
  end

  defp skip_current_cards(_lv, 0), do: :ok

  defp skip_current_cards(lv, count) do
    Enum.each(1..count, fn _ -> lv |> element("#training-skip") |> render_click() end)
  end

  defp default_pack do
    Training.get_pack!(@pack_slug)
  end

  defp default_card(index) do
    default_pack().cards |> Enum.at(index)
  end

  defp open_training(conn, user, path) do
    {:ok, lv, html} =
      conn
      |> log_in_user(user)
      |> live(path)

    render_async(lv)

    {:ok, lv, html}
  end

  defp import_master_pack! do
    ContentImporter.import_csv!(
      Path.expand("../../../../priv/training_content/master_pack.csv", __DIR__),
      slug: "master_pack",
      title: "Master Pack",
      description: "Imported question library from the original master pack CSV.",
      learning_types: ["personality", "style"]
    )
  end
end
