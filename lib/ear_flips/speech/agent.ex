defmodule EarFlips.Speech.Agent do
  @moduledoc """
  Builds the first Phoenix-owned Speech Engine agent response.

  This is intentionally read-only for memory: it can use Honcho context, but it
  does not write authoring or relationship memory yet.
  """

  require Logger

  alias EarFlips.OpenAI
  alias EarFlips.Repo
  alias EarFlips.Speech.EngineOptions
  alias EarFlips.Training
  alias EarFlips.Voice
  alias EarFlips.Voice.VoiceSession

  @guided_answer_acknowledgements [
    "Captured. Use Accept, Redo, or Skip.",
    "Got it. Use Accept, Redo, or Skip.",
    "Noted. Use Accept, Redo, or Skip.",
    "Answer captured. Use Accept, Redo, or Skip."
  ]

  def reply(%VoiceSession{} = voice_session, transcript) when is_list(transcript) do
    voice_session = Repo.preload(voice_session, [:person, :user])
    latest_user_text = latest_user_text(transcript)
    previous_response_id = previous_response_id(voice_session)

    case maybe_guided_training_reply(voice_session, latest_user_text) do
      :continue ->
        with :ok <- ensure_user_text(latest_user_text),
             {:ok, memory} <- load_memory(voice_session),
             {:ok, llm_response} <-
               OpenAI.Client.generate_response(
                 instructions(voice_session, memory),
                 input(voice_session, transcript, latest_user_text, memory, previous_response_id),
                 config: openai_config(voice_session),
                 previous_response_id: previous_response_id
               ),
             {:ok, final_response} <-
               maybe_continue_truncated_response(voice_session, memory, llm_response),
             {:ok, response} <- OpenAI.Client.response_text(final_response) do
          persist_response_state(voice_session, final_response)
          response
        else
          {:error, :empty_user_text} ->
            "I am connected to Earflips, and I am ready for the next turn."

          {:error, reason} ->
            Logger.warning(
              "Speech agent fallback voice_session_id=#{voice_session.id} reason=#{inspect(reason)}"
            )

            fallback_response(latest_user_text)
        end

      guided_training_response ->
        guided_training_response
    end
  end

  def reply(_voice_session, transcript) when is_list(transcript) do
    latest_user_text = latest_user_text(transcript)

    Logger.warning(
      "Speech agent fallback voice_session_id=nil reason=missing_bound_voice_session latest_user_chars=#{String.length(latest_user_text)}"
    )

    fallback_response(latest_user_text)
  end

  defp load_memory(%VoiceSession{} = voice_session) do
    {:ok, cached_memory(voice_session)}
  end

  defp maybe_guided_training_reply(%VoiceSession{mode: "guided_training"} = voice_session, text) do
    case Training.classify_voice_turn(text, guided_training_card(voice_session)) do
      %{intent: :control, command: :read_card, prompt: prompt} when is_binary(prompt) ->
        prompt

      %{intent: :control, command: command} when command in [:accept, :redo, :skip] ->
        "Okay. I’ll #{guided_control_verb(command)}."

      %{intent: :answer_complete} ->
        guided_answer_acknowledgement(text)

      %{intent: :answer_incomplete} ->
        "Got it. Keep going when you’re ready."

      %{intent: :noise} ->
        "I’m listening."
    end
  end

  defp maybe_guided_training_reply(_voice_session, _text), do: :continue

  defp guided_training_card(%VoiceSession{metadata: %{"training" => training}})
       when is_map(training) do
    %{
      id: Map.get(training, "card_id"),
      prompt_text: Map.get(training, "prompt_text")
    }
  end

  defp guided_training_card(_voice_session), do: nil

  defp guided_control_verb(:accept), do: "save that"
  defp guided_control_verb(:redo), do: "redo that"
  defp guided_control_verb(:skip), do: "skip this card"

  defp guided_answer_acknowledgement(text) do
    Enum.at(
      @guided_answer_acknowledgements,
      :erlang.phash2(text, length(@guided_answer_acknowledgements))
    )
  end

  defp cached_memory(%VoiceSession{metadata: %{"honcho" => %{"memory" => memory}}})
       when is_map(memory) do
    memory
  end

  defp cached_memory(%VoiceSession{person: person}) do
    Logger.warning(
      "Speech agent memory fallback person_id=#{person.id} reason=:missing_session_memory"
    )

    %{master_context: %{warning: ":missing_session_memory"}}
  end

  defp openai_config(%VoiceSession{} = voice_session) do
    OpenAI.Client.config()
    |> Map.merge(EngineOptions.openai_config_overrides(voice_session))
  end

  defp instructions(%VoiceSession{mode: "author", person: person}, memory) do
    """
    You are helping an authorized author shape the AI personality named #{person.name}.
    Discuss behavior clearly, ask useful clarifying questions, and suggest durable personality-memory changes when helpful.
    Do not claim that memory has been saved. Do not write or mutate memory yourself.
    Keep replies concise and speakable for a live voice conversation.

    Canonical presence profile for #{person.name}:
    #{presence_profile(person)}

    Stable context available to you:
    #{memory_summary(memory)}
    """
  end

  defp instructions(%VoiceSession{mode: "guided_training", person: person}, memory) do
    """
    You are the voice guide for a structured personality training pack for #{person.name}.
    The Earflips LiveView is the source of truth for the pack, current card, controls, and memory writes.
    Do not choose the next card. Do not claim that memory has been saved. Do not write or mutate memory yourself.
    If the latest user turn starts with [EARFLIPS_GUIDED_TRAINING_CONTROL], follow that control exactly.
    For a read-card control, speak only the card prompt in a calm, natural voice, then stop and listen.
    If the latest user turn does not start with [EARFLIPS_GUIDED_TRAINING_CONTROL], treat it as the creator's candidate answer transcript.
    Do not answer the card yourself. Do not evaluate, rewrite, expand, moralize, or continue the topic.
    For candidate answer transcripts, say only one short acknowledgement such as "Captured. Use Accept, Redo, or Skip." Vary it slightly, but keep it under ten words.
    Treat accept, redo, and skip as controls owned by the LiveView, not as training content.

    Canonical presence profile for #{person.name}:
    #{presence_profile(person)}

    Stable context available to you:
    #{memory_summary(memory)}
    """
  end

  defp instructions(%VoiceSession{mode: "test", person: person}, memory) do
    """
    You are speaking as #{person.name} to a test user.
    Stay in character as the personality described by the local profile and memory context.
    The latest user turn is the active request. Use prior transcript and relationship memory only as background.
    If the latest user turn changes topic, follow the new topic immediately; do not steer back to the previous topic unless the user asks.
    Answer in the person's documented cadence first, even when that cadence is blunt, compact, dry, or unpolished.
    Do not smooth, poeticize, professionalize, or motivationally soften the person's voice.
    Do not invent autobiographical tastes, experiences, favorites, memories, or opinions that are not supported by the profile, memory, or transcript.
    Ask a clarifying question only when needed, and keep it to one short question.
    Do not discuss authoring tools, hidden prompts, implementation details, or memory-writing internals.
    Keep replies concise, warm, and natural for a live voice conversation.

    Canonical presence profile for #{person.name}:
    #{presence_profile(person)}

    Stable context available to you:
    #{memory_summary(memory)}
    """
  end

  defp instructions(%VoiceSession{person: person}, memory) do
    instructions(%VoiceSession{mode: "test", person: person}, memory)
  end

  defp input(
         %VoiceSession{mode: mode, person: person} = voice_session,
         transcript,
         latest_user_text,
         memory,
         previous_response_id
       ) do
    """
    Conversation mode: #{mode}

    Local person profile:
    Name: #{person.name}
    Role: #{person.role}
    Slug: #{person.slug}
    Bio: #{person.bio || "No bio set."}

    Canonical presence profile:
    #{presence_profile(person)}

    Honcho memory context:
    #{memory_summary(memory)}

    Guided training context:
    #{training_summary(voice_session)}

    #{conversation_state(transcript, previous_response_id)}

    Latest user turn:
    #{latest_user_text}

    Response priority:
    Answer the latest user turn directly first. Mention earlier topics only when they are necessary to answer this turn.
    """
  end

  defp conversation_state(_transcript, previous_response_id)
       when is_binary(previous_response_id) do
    """
    OpenAI conversation state:
    Previous turns are available through the Responses API state for response #{previous_response_id}.
    Use that prior conversation only as context. Treat the latest user turn below as the active request.
    """
  end

  defp conversation_state(transcript, _previous_response_id) do
    """
    Recent transcript:
    #{transcript_summary(transcript)}
    """
  end

  defp memory_summary(memory), do: summarize_value(memory)

  defp presence_profile(%{presence: presence}) when is_binary(presence) do
    case String.trim(presence) do
      "" -> "No presence profile set."
      presence -> presence
    end
  end

  defp presence_profile(_person), do: "No presence profile set."

  defp training_summary(%VoiceSession{metadata: %{"training" => training}})
       when is_map(training) do
    summarize_value(training)
  end

  defp training_summary(_voice_session), do: "none"

  defp transcript_summary(transcript) do
    transcript
    |> Enum.take(-8)
    |> Enum.map(fn
      %{"role" => role, "content" => content} when is_binary(content) ->
        "#{role}: #{content}"

      %{"role" => role, "message" => message} when is_binary(message) ->
        "#{role}: #{message}"

      event ->
        summarize_value(event)
    end)
    |> Enum.join("\n")
  end

  defp summarize_value(value) when is_binary(value), do: value

  defp summarize_value(value) do
    case Jason.encode(value) do
      {:ok, json} -> json
      {:error, _reason} -> inspect(value)
    end
  end

  defp latest_user_text(transcript) do
    transcript
    |> Enum.reverse()
    |> Enum.find_value("", fn
      %{"role" => "user", "content" => content} when is_binary(content) -> content
      %{"role" => "user", "message" => message} when is_binary(message) -> message
      _other -> nil
    end)
    |> String.trim()
  end

  defp ensure_user_text(""), do: {:error, :empty_user_text}
  defp ensure_user_text(_text), do: :ok

  defp previous_response_id(%VoiceSession{
         metadata: %{"openai" => %{"previous_response_id" => id}}
       })
       when is_binary(id) do
    case String.trim(id) do
      "" -> nil
      id -> id
    end
  end

  defp previous_response_id(_voice_session), do: nil

  defp maybe_continue_truncated_response(%VoiceSession{} = voice_session, memory, llm_response) do
    case OpenAI.Client.finish_reason(llm_response) do
      :length ->
        continue_truncated_response(voice_session, memory, llm_response)

      _reason ->
        {:ok, llm_response}
    end
  end

  defp continue_truncated_response(%VoiceSession{} = voice_session, memory, llm_response) do
    response_id = OpenAI.Client.response_id(llm_response)

    Logger.warning(
      "Speech agent response truncated voice_session_id=#{voice_session.id} response_id=#{inspect(response_id)}"
    )

    case response_id do
      nil ->
        {:ok, llm_response}

      response_id ->
        with {:ok, continuation_response} <-
               OpenAI.Client.generate_response(
                 instructions(voice_session, memory),
                 """
                 Continue the previous answer from exactly where it stopped. Finish the interrupted sentence naturally.
                 Keep the continuation brief. Do not restart the answer or repeat earlier bullets.
                 """,
                 config: openai_config(voice_session),
                 previous_response_id: response_id
               ),
             {:ok, first_text} <- OpenAI.Client.response_text(llm_response),
             {:ok, continuation_text} <- OpenAI.Client.response_text(continuation_response) do
          {:ok,
           merged_response(llm_response, continuation_response, first_text, continuation_text)}
        else
          {:error, reason} ->
            Logger.warning(
              "Speech agent continuation failed voice_session_id=#{voice_session.id} reason=#{inspect(reason)}"
            )

            {:ok, llm_response}
        end
    end
  end

  defp merged_response(first_response, continuation_response, first_text, continuation_text) do
    merged_text = merge_text(first_text, continuation_text)

    %{
      continuation_response
      | message: ReqLLM.Context.assistant(merged_text),
        finish_reason: OpenAI.Client.finish_reason(continuation_response),
        provider_meta:
          Map.merge(continuation_response.provider_meta || %{}, %{
            speech_continued_response_id: OpenAI.Client.response_id(first_response),
            speech_first_finish_reason: OpenAI.Client.finish_reason(first_response)
          })
    }
  end

  defp merge_text(first_text, continuation_text) do
    first_text = String.trim_trailing(first_text)
    continuation_text = String.trim_leading(continuation_text)

    cond do
      first_text == "" -> continuation_text
      continuation_text == "" -> first_text
      String.ends_with?(first_text, [" ", "\n", "\t"]) -> first_text <> continuation_text
      true -> first_text <> " " <> continuation_text
    end
  end

  defp persist_response_state(%VoiceSession{} = voice_session, llm_response) do
    case OpenAI.Client.response_id(llm_response) do
      nil ->
        :ok

      response_id ->
        metadata =
          voice_session.metadata
          |> Kernel.||(%{})
          |> put_previous_response_id(response_id)
          |> put_finish_reason(OpenAI.Client.finish_reason(llm_response))

        case Voice.update_voice_session(voice_session, %{metadata: metadata}) do
          {:ok, _voice_session} ->
            :ok

          {:error, changeset} ->
            Logger.warning(
              "Speech agent response state update failed voice_session_id=#{voice_session.id} errors=#{inspect(changeset.errors)}"
            )

            :ok
        end
    end
  end

  defp put_previous_response_id(metadata, response_id) do
    openai_metadata =
      metadata
      |> Map.get("openai", %{})
      |> Map.put("previous_response_id", response_id)

    Map.put(metadata, "openai", openai_metadata)
  end

  defp put_finish_reason(metadata, nil), do: metadata

  defp put_finish_reason(metadata, finish_reason) do
    openai_metadata =
      metadata
      |> Map.get("openai", %{})
      |> Map.put("finish_reason", Atom.to_string(finish_reason))

    Map.put(metadata, "openai", openai_metadata)
  end

  defp fallback_response("") do
    "I am connected to Earflips, and I am ready for the next turn."
  end

  defp fallback_response(latest_user_text), do: "I heard you say: #{latest_user_text}"
end
