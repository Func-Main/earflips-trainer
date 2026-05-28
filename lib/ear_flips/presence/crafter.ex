defmodule EarFlips.Presence.Crafter do
  @moduledoc """
  Crafts a canonical Presence profile from guided training answers.
  """

  alias EarFlips.Accounts.Scope
  alias EarFlips.Catalog.Person
  alias EarFlips.OpenAI
  alias EarFlips.Training

  @model "gpt-5.5"
  @reasoning_effort :medium
  @default_max_tokens 1_800

  def craft(%Scope{} = scope, %Person{} = person, opts \\ []) do
    answers = Training.list_presence_craft_answers(scope, person)

    if answers == [] do
      {:error, :no_training_answers}
    else
      with {:ok, presence} <-
             OpenAI.Client.generate_text(
               instructions(person),
               input(person, answers),
               openai_options(opts)
             ) do
        clean_presence(presence)
      end
    end
  end

  def normalize_presence(presence) when is_binary(presence) do
    presence
    |> String.trim()
    |> String.replace(~r/^\h+(?=#)/m, "")
  end

  def normalize_presence(_presence), do: ""

  defp instructions(%Person{} = person) do
    """
    You are Presence Crafter for Earflips.

    Your job is to turn a person's guided training answers into a compact canonical Presence profile.
    The Presence profile will be injected into future prompts for #{person.name}, so it must be useful for an LLM trying to speak as this person.

    Requirements:
    - Write in concise Markdown.
    - Infer personality, worldview, values, taste, conversational style, cadence, and recurring verbal habits.
    - Preserve strong evidence from the answers without overclaiming.
    - Capture how the person answers, not only what they believe.
    - Preserve bluntness, compactness, dryness, awkwardness, hesitation, or practical phrasing as usable voice guidance when the answers show it.
    - Do not smooth the person into a generically warm, polished, poetic, therapeutic, or motivational assistant.
    - Do not invent favorites, tastes, personal memories, or opinions that are not supported by the answers or existing presence.
    - Include rejected patterns when the answers imply them.
    - Prefer durable guidance over biographical trivia.
    - Do not mention Earflips, Honcho, training packs, LLMs, prompts, or this crafting task.
    - Output only the Presence profile, with no wrapper commentary.

    Use this section structure:
    # Presence
    ## Essence
    ## Personality
    ## Values And Worldview
    ## Conversational Style
    ## Voice Patterns
    ## Boundaries And Rejected Patterns
    ## Canonical Examples
    """
  end

  defp input(%Person{} = person, answers) do
    """
    <person>
    Name: #{person.name}
    Role: #{person.role}
    Slug: #{person.slug}
    Bio: #{present_or(person.bio, "No bio set.")}
    Existing presence:
    #{present_or(person.presence, "No existing presence profile.")}
    </person>

    <training_answers>
    #{answers_text(answers)}
    </training_answers>
    """
  end

  defp answers_text(answers) do
    answers
    |> Enum.with_index(1)
    |> Enum.map_join("\n\n", fn {answer, index} ->
      learning_types =
        answer.metadata
        |> Map.get("learning_types", [])
        |> List.wrap()
        |> Enum.join(", ")

      """
      <answer index="#{index}">
      Pack: #{answer.pack_slug}
      Card: #{answer.card_id}
      Question: #{answer.prompt_text}
      Learning types: #{present_or(learning_types, "unspecified")}
      Status: #{answer.status}
      Creator answer:
      #{answer.transcript}
      </answer>
      """
    end)
  end

  defp openai_options(opts) do
    config =
      opts
      |> Keyword.get(:config, OpenAI.Client.config())
      |> Enum.into(%{})
      |> Map.put(:model, @model)
      |> Map.put(:reasoning_effort, @reasoning_effort)
      |> Map.put(:max_tokens, Keyword.get(opts, :max_tokens, @default_max_tokens))

    Keyword.put(opts, :config, config)
  end

  defp clean_presence(presence) do
    presence =
      presence
      |> normalize_presence()
      |> strip_fence("```markdown")
      |> strip_fence("```md")
      |> strip_fence("```")
      |> normalize_presence()

    if presence == "", do: {:error, :empty_presence}, else: {:ok, presence}
  end

  defp strip_fence(text, fence) do
    if String.starts_with?(text, fence) and String.ends_with?(text, "```") do
      text
      |> String.trim_leading(fence)
      |> String.trim_trailing("```")
    else
      text
    end
  end

  defp present_or(value, fallback) when is_binary(value) do
    case String.trim(value) do
      "" -> fallback
      value -> value
    end
  end

  defp present_or(_value, fallback), do: fallback
end
