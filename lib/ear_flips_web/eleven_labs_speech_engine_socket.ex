defmodule EarFlipsWeb.ElevenLabsSpeechEngineSocket do
  @moduledoc """
  Raw WebSocket endpoint for ElevenLabs Speech Engine callbacks.

  This module intentionally does not use Phoenix Channels because Speech Engine
  connects as a generic WebSocket client rather than as a Phoenix client.
  """

  require Logger

  alias EarFlips.Honcho
  alias EarFlips.Speech
  alias EarFlips.Voice

  @behaviour WebSock

  @impl WebSock
  def init(params) do
    conversation_id = params["conversation_id"] || params["conversationId"]
    voice_session = find_voice_session(params, conversation_id)

    state = %{
      conversation_id: conversation_id,
      voice_session: voice_session,
      transcript: [],
      current_event_id: nil
    }

    {:ok, state}
  end

  @impl WebSock
  def handle_in({payload, [opcode: :text]}, state) do
    message = decode_message(payload)

    case message do
      %{"type" => "init", "conversation_id" => conversation_id} ->
        state =
          state
          |> bind_conversation(conversation_id)
          |> store_event(message)

        {:ok, state}

      %{"type" => "user_transcript", "user_transcript" => transcript, "event_id" => event_id}
      when is_list(transcript) ->
        state =
          state
          |> Map.put(:current_event_id, event_id)
          |> refresh_voice_session()
          |> store_event(message)

        Honcho.Memory.enqueue_turn_write(
          state.voice_session,
          :user,
          latest_user_text(transcript)
        )

        {:reply, :ok, agent_response_frames(transcript, event_id, state.voice_session), state}

      %{"type" => "ping"} ->
        {:reply, :ok, text_frame(%{type: "pong"}), state}

      %{"type" => "close"} ->
        {:stop, :normal, state}

      %{"type" => "error"} ->
        state = store_event(state, message)
        Logger.warning("Speech Engine socket error: #{inspect(message)}")
        {:ok, state}

      %{"conversation_id" => conversation_id} ->
        {:ok, bind_conversation(state, conversation_id)}

      %{"conversationId" => conversation_id} ->
        {:ok, bind_conversation(state, conversation_id)}

      _ ->
        state = store_event(state, message)
        {:ok, state}
    end
  end

  def handle_in({_payload, [opcode: :binary]}, state) do
    {:ok, state}
  end

  @impl WebSock
  def handle_info(message, state) do
    Logger.debug("Unhandled Speech Engine socket message: #{inspect(message)}")
    {:ok, state}
  end

  @impl WebSock
  def terminate(reason, state) do
    if state.voice_session do
      transcript = state.transcript |> Enum.reverse() |> then(&%{events: &1})
      Voice.finish_voice_session(state.voice_session, %{transcript: transcript})
    end

    Logger.debug("Speech Engine socket terminated: #{inspect(reason)}")
    :ok
  end

  defp decode_message(payload) do
    case Jason.decode(payload) do
      {:ok, message} when is_map(message) -> message
      _ -> %{"type" => "raw", "payload" => payload}
    end
  end

  defp find_voice_session(params, conversation_id) do
    cond do
      present?(params["voice_session_id"]) ->
        Voice.get_voice_session!(params["voice_session_id"])

      present?(conversation_id) ->
        Voice.get_voice_session_by_conversation_id(conversation_id)

      true ->
        nil
    end
  rescue
    Ecto.NoResultsError -> nil
  end

  defp bind_conversation(%{voice_session: nil} = state, conversation_id) do
    voice_session = Voice.get_voice_session_by_conversation_id(conversation_id)

    %{state | conversation_id: conversation_id, voice_session: voice_session}
  end

  defp bind_conversation(state, conversation_id) do
    voice_session =
      if state.voice_session do
        case Voice.bind_conversation(state.voice_session, conversation_id) do
          {:ok, voice_session} ->
            voice_session

          {:error, changeset} ->
            Logger.warning(
              "Speech Engine bind failed conversation_id=#{inspect(conversation_id)} voice_session_id=#{state.voice_session.id} reason=#{inspect(changeset.errors)}"
            )

            state.voice_session
        end
      end

    %{state | conversation_id: conversation_id, voice_session: voice_session}
  end

  defp store_event(state, message), do: update_in(state.transcript, &[message | &1])

  defp refresh_voice_session(%{voice_session: nil, conversation_id: conversation_id} = state)
       when is_binary(conversation_id) do
    voice_session = Voice.get_voice_session_by_conversation_id(conversation_id)

    if is_nil(voice_session) do
      Logger.warning(
        "Speech Engine refresh binding failed conversation_id=#{inspect(conversation_id)} reason=voice_session_not_found"
      )
    end

    %{state | voice_session: voice_session}
  end

  defp refresh_voice_session(%{voice_session: voice_session} = state)
       when not is_nil(voice_session) do
    %{state | voice_session: Voice.get_voice_session!(voice_session.id)}
  rescue
    Ecto.NoResultsError -> %{state | voice_session: nil}
  end

  defp refresh_voice_session(state), do: state

  defp agent_response_frames(transcript, event_id, voice_session) do
    response = Speech.Agent.reply(voice_session, transcript)

    Honcho.Memory.enqueue_turn_write(voice_session, :assistant, response)

    [
      text_frame(%{
        type: "agent_response",
        content: response,
        event_id: event_id,
        is_final: false
      }),
      text_frame(%{
        type: "agent_response",
        content: "",
        event_id: event_id,
        is_final: true
      })
    ]
  end

  defp text_frame(payload), do: {:text, Jason.encode!(payload)}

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

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_value), do: false
end
