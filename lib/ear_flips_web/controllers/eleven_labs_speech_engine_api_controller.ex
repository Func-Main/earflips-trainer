defmodule EarFlipsWeb.ElevenLabsSpeechEngineApiController do
  use EarFlipsWeb, :controller

  require Logger

  alias EarFlips.Catalog
  alias EarFlips.ElevenLabs.Client
  alias EarFlips.Speech
  alias EarFlips.Speech.EngineOptions
  alias EarFlips.Voice

  def create_token(conn, %{"person_id" => person_id} = params) do
    mode = Map.get(params, "mode", "test")
    scope = conn.assigns.current_scope
    person = Catalog.get_person!(scope, person_id)

    Logger.info(
      "Speech Engine token requested user_id=#{scope.user.id} person_id=#{person.id} mode=#{mode}"
    )

    with :ok <- authorize_mode(scope, person, mode),
         {:ok, engine_metadata} <- EngineOptions.from_params(params),
         metadata = put_training_metadata(engine_metadata, params),
         {:ok, person} <- Catalog.ensure_person_speech_engine(scope, person),
         speech_engine_id = person_speech_engine_id(person),
         {:ok, voice_session} <-
           Voice.start_voice_session(
             scope,
             person,
             mode,
             put_voice_metadata(metadata, person, speech_engine_id)
           ),
         {:ok, token} <- Client.get_conversation_token(speech_engine_id: speech_engine_id) do
      Logger.info(
        "Speech Engine token created voice_session_id=#{voice_session.id} user_id=#{scope.user.id} person_id=#{person.id} mode=#{mode} honcho_session_id=#{inspect(voice_session.honcho_session_id)}"
      )

      json(conn, %{
        conversation_token: token,
        voice_session_id: voice_session.id,
        speech_engine_id: speech_engine_id,
        voice_id: person.voice_id
      })
    else
      {:error, :forbidden} ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "forbidden"})

      {:error, :invalid_mode} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid_mode"})

      {:error, :invalid_model} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid_model"})

      {:error, :invalid_reasoning_effort} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid_reasoning_effort"})

      {:error, :invalid_max_tokens} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid_max_tokens"})

      {:error, reason} ->
        conn
        |> put_status(:bad_gateway)
        |> json(%{error: "could_not_create_conversation_token", reason: inspect(reason)})
    end
  end

  def create_token(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "person_id_required"})
  end

  def bind_browser_session(
        conn,
        %{"voice_session_id" => voice_session_id, "conversation_id" => conversation_id}
      ) do
    with {:ok, voice_session} <- scoped_voice_session(conn, voice_session_id),
         true <- present?(conversation_id),
         {:ok, voice_session} <- Voice.bind_conversation(voice_session, conversation_id) do
      json(conn, %{
        status: "ok",
        voice_session_id: voice_session.id,
        conversation_id: voice_session.conversation_id
      })
    else
      false ->
        Logger.warning(
          "Speech Engine browser bind failed voice_session_id=#{inspect(voice_session_id)} reason=missing_conversation_id"
        )

        conn
        |> put_status(:bad_request)
        |> json(%{error: "conversation_id_required"})

      {:error, :not_found} ->
        Logger.warning(
          "Speech Engine browser bind failed voice_session_id=#{inspect(voice_session_id)} conversation_id=#{inspect(conversation_id)} user_id=#{conn.assigns.current_scope.user.id} reason=voice_session_not_found"
        )

        conn
        |> put_status(:not_found)
        |> json(%{error: "voice_session_not_found"})

      {:error, _changeset} ->
        Logger.warning(
          "Speech Engine browser bind failed voice_session_id=#{inspect(voice_session_id)} conversation_id=#{inspect(conversation_id)} reason=changeset"
        )

        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "could_not_bind_conversation"})
    end
  end

  def bind_browser_session(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "voice_session_id_and_conversation_id_required"})
  end

  def init(conn, params) do
    with :ok <- authorize_internal(conn),
         {:ok, voice_session} <- bind_voice_session(params) do
      json(conn, %{
        status: "ok",
        voice_session_id: voice_session && voice_session.id
      })
    else
      {:error, :unauthorized} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "unauthorized"})

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "could_not_bind_conversation", reason: inspect(reason)})
    end
  end

  def turn(conn, params) do
    with :ok <- authorize_internal(conn),
         {:ok, voice_session} <- voice_session_from_params(params) do
      transcript = Map.get(params, "transcript", [])
      text = Speech.Agent.reply(voice_session, transcript)

      conn
      |> put_resp_content_type("text/plain")
      |> send_resp(200, text)
    else
      {:error, :unauthorized} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "unauthorized"})

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "could_not_generate_turn", reason: inspect(reason)})
    end
  end

  def close(conn, params) do
    with :ok <- authorize_internal(conn),
         {:ok, voice_session} <- voice_session_from_params(params) do
      Voice.finish_voice_session(voice_session, %{
        transcript: %{"events" => Map.get(params, "transcript", [])}
      })

      json(conn, %{status: "ok"})
    else
      {:ok, nil} ->
        json(conn, %{status: "ok", warning: "voice_session_not_found"})

      {:error, :unauthorized} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "unauthorized"})

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "could_not_close_conversation", reason: inspect(reason)})
    end
  end

  defp bind_voice_session(params) do
    conversation_id = Map.get(params, "conversation_id")

    with {:ok, voice_session} <- voice_session_from_params(params) do
      cond do
        is_nil(voice_session) ->
          {:ok, nil}

        present?(conversation_id) ->
          Voice.bind_conversation(voice_session, conversation_id)

        true ->
          {:ok, voice_session}
      end
    end
  end

  defp voice_session_from_params(%{"voice_session_id" => voice_session_id})
       when is_integer(voice_session_id) or is_binary(voice_session_id) do
    {:ok, Voice.get_voice_session!(voice_session_id)}
  rescue
    Ecto.NoResultsError -> {:ok, nil}
  end

  defp voice_session_from_params(%{"conversation_id" => conversation_id})
       when is_binary(conversation_id) do
    {:ok, Voice.get_voice_session_by_conversation_id(conversation_id)}
  end

  defp voice_session_from_params(_params), do: {:ok, nil}

  defp scoped_voice_session(conn, voice_session_id) do
    conn.assigns.current_scope
    |> Voice.list_voice_sessions()
    |> Enum.find(&(&1.id == voice_session_id))
    |> case do
      nil -> {:error, :not_found}
      voice_session -> {:ok, voice_session}
    end
  end

  defp authorize_mode(_scope, _person, "test"), do: :ok

  defp authorize_mode(scope, person, "author") do
    if Catalog.can_author_person?(scope, person), do: :ok, else: {:error, :forbidden}
  end

  defp authorize_mode(scope, person, "guided_training") do
    if Catalog.can_author_person?(scope, person), do: :ok, else: {:error, :forbidden}
  end

  defp authorize_mode(_scope, _person, _mode), do: {:error, :invalid_mode}

  defp authorize_internal(conn) do
    expected_token = eleven_labs_config(:internal_token)
    provided_token = bearer_token(conn)

    if present?(expected_token) and byte_size(provided_token) == byte_size(expected_token) and
         Plug.Crypto.secure_compare(provided_token, expected_token) do
      :ok
    else
      {:error, :unauthorized}
    end
  end

  defp bearer_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _] -> token
      _ -> ""
    end
  end

  defp eleven_labs_config(key) do
    :ear_flips
    |> Application.get_env(EarFlips.ElevenLabs, [])
    |> Keyword.get(key)
  end

  defp person_speech_engine_id(%{speech_engine_id: speech_engine_id})
       when is_binary(speech_engine_id) and speech_engine_id != "" do
    speech_engine_id
  end

  defp person_speech_engine_id(_person), do: eleven_labs_config(:speech_engine_id)

  defp put_voice_metadata(metadata, %{voice_id: voice_id}, speech_engine_id)
       when is_map(metadata) and is_binary(voice_id) and voice_id != "" do
    Map.put(metadata, "elevenlabs", %{
      "voice_id" => voice_id,
      "speech_engine_id" => speech_engine_id
    })
  end

  defp put_voice_metadata(metadata, _person, _speech_engine_id), do: metadata

  defp put_training_metadata(metadata, %{"mode" => "guided_training"} = params) do
    Map.put(metadata, "training", %{
      "pack_slug" => Map.get(params, "pack_slug"),
      "card_id" => Map.get(params, "card_id"),
      "prompt_text" => Map.get(params, "prompt_text"),
      "honcho_session_id" => Map.get(params, "honcho_session_id")
    })
  end

  defp put_training_metadata(metadata, _params), do: metadata

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_value), do: false
end
