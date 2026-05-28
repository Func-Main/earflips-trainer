defmodule EarFlipsWeb.AdminLive.TrainingContentTest do
  use EarFlipsWeb.ConnCase

  import Phoenix.LiveViewTest
  import EarFlips.AccountsFixtures

  alias EarFlips.Training.ContentImporter

  test "authenticated user can browse default training content", %{conn: conn} do
    user = user_fixture()

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/training-content")

    assert has_element?(lv, "#training-content-browser")
    assert has_element?(lv, "a[aria-current='page']", "Training content")

    assert has_element?(
             lv,
             "#training-collection-master_pack[aria-current='page']",
             "Master Pack"
           )

    assert has_element?(lv, "#training-content-summary", "50")
    assert has_element?(lv, "#training-category-love_relationships", "Love & Relationships")

    assert has_element?(
             lv,
             "#training-prompt-result-count",
             "Showing 1-50 of 50 matching prompts"
           )

    assert has_element?(
             lv,
             "#training-prompt-list",
             "If you could get rid of one bit of emotional baggage"
           )

    assert has_element?(
             lv,
             "#training-prompt-list",
             "When was the last time you stepped outside"
           )
  end

  test "authenticated user can browse presence big five training content", %{conn: conn} do
    user = user_fixture()

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/training-content/presence_big_five")

    assert has_element?(
             lv,
             "#training-collection-presence_big_five[aria-current='page']",
             "Presence: The Big Five"
           )

    assert has_element?(lv, "#training-content-summary", "20")
    assert has_element?(lv, "#training-category-openness", "Openness")

    assert has_element?(
             lv,
             "#training-prompt-result-count",
             "Showing 1-20 of 20 matching prompts"
           )

    assert has_element?(lv, "#training-prompt-big_five_openness_curiosity")

    assert has_element?(
             lv,
             "#training-prompt-text-big_five_openness_curiosity",
             "When you encounter unfamiliar ideas"
           )
  end

  test "authenticated user can browse presence communication style humor prompts", %{conn: conn} do
    user = user_fixture()

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/training-content/presence_communication_style")

    assert has_element?(
             lv,
             "#training-collection-presence_communication_style[aria-current='page']",
             "Presence: Communication Style"
           )

    assert has_element?(lv, "#training-content-summary", "20")
    assert has_element?(lv, "#training-category-humor_and_play", "Humor and play")

    assert has_element?(
             lv,
             "#training-prompt-result-count",
             "Showing 1-20 of 20 matching prompts"
           )

    assert has_element?(lv, "#training-prompt-communication_humor_playful_reply")

    assert has_element?(
             lv,
             "#training-prompt-text-communication_humor_playful_reply",
             "I ordered a salad"
           )
  end

  test "authenticated user can browse presence values and social views", %{conn: conn} do
    user = user_fixture()

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/training-content/presence_values_social_views")

    assert has_element?(
             lv,
             "#training-collection-presence_values_social_views[aria-current='page']",
             "Presence: Values and Social Views"
           )

    assert has_element?(lv, "#training-content-summary", "30")
    assert has_element?(lv, "#training-category-care_and_harm", "Care and harm")
    assert has_element?(lv, "#training-category-power_and_public_life", "Power and public life")
    assert has_element?(lv, "#training-category-big_political_topics", "Big political topics")

    assert has_element?(
             lv,
             "#training-prompt-result-count",
             "Showing 1-30 of 30 matching prompts"
           )

    assert has_element?(lv, "#training-prompt-values_care_mocked_identity")

    assert has_element?(
             lv,
             "#training-prompt-text-values_care_mocked_identity",
             "being mocked"
           )

    assert has_element?(lv, "#training-prompt-values_big_topics_universal_basic_income")
  end

  test "authenticated user can browse imported master pack with hints", %{conn: conn} do
    user = user_fixture()

    ContentImporter.import_csv!(
      Path.expand("../../../../priv/training_content/master_pack.csv", __DIR__),
      slug: "master_pack",
      title: "Master Pack",
      description: "Imported question library from the original master pack CSV.",
      learning_types: ["personality", "style"]
    )

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/training-content/master_pack")

    assert has_element?(
             lv,
             "#training-collection-master_pack[aria-current='page']",
             "Master Pack"
           )

    assert has_element?(lv, "#training-content-summary", "50")
    assert has_element?(lv, "#training-category-love_relationships", "Love & Relationships")

    assert has_element?(
             lv,
             "#training-prompt-result-count",
             "Showing 1-50 of 50 matching prompts"
           )

    refute has_element?(lv, "#training-prompt-pagination")
    assert has_element?(lv, "#training-prompt-list", "When was the last time you stepped outside")
    assert has_element?(lv, "#training-prompt-list", "What are you going to do next?")
  end

  test "category and search filters narrow imported prompts", %{conn: conn} do
    user = user_fixture()

    ContentImporter.import_csv!(
      Path.expand("../../../../priv/training_content/master_pack.csv", __DIR__),
      slug: "master_pack",
      title: "Master Pack",
      description: "Imported question library from the original master pack CSV.",
      learning_types: ["personality", "style"]
    )

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/training-content/master_pack?category=work_money")

    assert has_element?(lv, "#training-category-work_money[aria-current='page']", "Work & Money")

    assert has_element?(
             lv,
             "#training-prompt-result-count",
             "Showing 1-8 of 8 matching prompts"
           )

    assert has_element?(lv, "#training-prompt-list", "How much rejection")

    lv
    |> form("#training-content-search", %{"filters" => %{"q" => "monogamy"}})
    |> render_change()

    assert_patch(lv, ~p"/training-content/master_pack?category=work_money&q=monogamy")
    assert has_element?(lv, "#training-prompt-empty")

    lv |> element("#training-clear-filters") |> render_click()

    assert_patch(lv, ~p"/training-content/master_pack")
  end

  test "out of range pagination is normalized and preserves filters", %{conn: conn} do
    user = user_fixture()

    ContentImporter.import_csv!(
      Path.expand("../../../../priv/training_content/master_pack.csv", __DIR__),
      slug: "master_pack",
      title: "Master Pack",
      description: "Imported question library from the original master pack CSV.",
      learning_types: ["personality", "style"]
    )

    {:ok, lv, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/training-content/master_pack?category=work_money&page=2")

    assert has_element?(
             lv,
             "#training-prompt-result-count",
             "Showing 1-8 of 8 matching prompts"
           )

    lv
    |> form("#training-content-search", %{"filters" => %{"q" => "career"}})
    |> render_change()

    assert_patch(lv, ~p"/training-content/master_pack?category=work_money&q=career")
  end
end
