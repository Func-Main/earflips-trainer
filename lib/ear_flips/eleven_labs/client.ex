defmodule EarFlips.ElevenLabs.Client do
  @moduledoc """
  Small ElevenLabs API client for the Speech Engine spike.
  """

  @app_config_key EarFlips.ElevenLabs

  def config do
    Application.get_env(:ear_flips, @app_config_key, [])
    |> Enum.into(%{})
  end

  def configured?(config \\ config()) do
    config = normalize_config(config)

    present?(Map.get(config, :api_key)) and
      present?(Map.get(config, :speech_engine_id)) and
      present?(Map.get(config, :base_url))
  end

  def get_conversation_token(opts \\ []) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)
    speech_engine_id = Keyword.get(opts, :speech_engine_id, Map.get(config, :speech_engine_id))

    with :ok <- ensure_configured(config) do
      config
      |> request()
      |> Req.get(
        Keyword.merge(
          [
            url: conversation_token_url(config),
            params: %{agent_id: speech_engine_id}
          ],
          req_options
        )
      )
      |> normalize_token_response()
    end
  end

  def get_speech_engine(speech_engine_id, opts \\ []) when is_binary(speech_engine_id) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    with :ok <- ensure_configured(config) do
      config
      |> request()
      |> Req.get(
        Keyword.merge(
          [
            url: speech_engine_url(config, speech_engine_id)
          ],
          req_options
        )
      )
      |> normalize_speech_engine_response()
    end
  end

  def create_person_speech_engine(name, voice_id, opts \\ [])
      when is_binary(name) and is_binary(voice_id) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    with :ok <- ensure_configured(config),
         {:ok, base_engine} <- get_speech_engine(Map.get(config, :speech_engine_id), opts) do
      payload = person_speech_engine_payload(base_engine, name, voice_id)

      config
      |> request()
      |> Req.post(
        Keyword.merge(
          [
            url: speech_engines_url(config),
            json: payload
          ],
          req_options
        )
      )
      |> normalize_created_speech_engine_response()
    end
  end

  defp request(config) do
    Req.new(
      headers: [
        {"accept", "application/json"},
        {"xi-api-key", Map.get(config, :api_key)}
      ],
      retry: false
    )
  end

  defp normalize_token_response({:ok, %Req.Response{status: status, body: %{"token" => token}}})
       when status in 200..299 and is_binary(token) do
    {:ok, token}
  end

  defp normalize_token_response({:ok, %Req.Response{status: status, body: body}})
       when status in 200..299 do
    {:error, {:unexpected_response, body}}
  end

  defp normalize_token_response({:ok, %Req.Response{status: status, body: body}}) do
    {:error, {:http_error, status, body}}
  end

  defp normalize_token_response({:error, exception}), do: {:error, {:request_failed, exception}}

  defp normalize_speech_engine_response({:ok, %Req.Response{status: status, body: body}})
       when status in 200..299 and is_map(body) do
    {:ok, body}
  end

  defp normalize_speech_engine_response({:ok, %Req.Response{status: status, body: body}}) do
    {:error, {:http_error, status, body}}
  end

  defp normalize_speech_engine_response({:error, exception}),
    do: {:error, {:request_failed, exception}}

  defp normalize_created_speech_engine_response(
         {:ok, %Req.Response{status: status, body: %{"speech_engine_id" => speech_engine_id}}}
       )
       when status in 200..299 and is_binary(speech_engine_id) do
    {:ok, speech_engine_id}
  end

  defp normalize_created_speech_engine_response({:ok, %Req.Response{status: status, body: body}})
       when status in 200..299 do
    {:error, {:unexpected_response, body}}
  end

  defp normalize_created_speech_engine_response({:ok, %Req.Response{status: status, body: body}}) do
    {:error, {:http_error, status, body}}
  end

  defp normalize_created_speech_engine_response({:error, exception}),
    do: {:error, {:request_failed, exception}}

  defp ensure_configured(config) do
    if configured?(config), do: :ok, else: {:error, :missing_config}
  end

  defp conversation_token_url(config) do
    base_url = config |> Map.get(:base_url) |> String.trim_trailing("/")
    "#{base_url}/convai/conversation/token"
  end

  defp speech_engines_url(config) do
    base_url = config |> Map.get(:base_url) |> String.trim_trailing("/")
    "#{base_url}/speech-engine"
  end

  defp speech_engine_url(config, speech_engine_id) do
    "#{speech_engines_url(config)}/#{speech_engine_id}"
  end

  defp person_speech_engine_payload(base_engine, name, voice_id) do
    tts =
      base_engine
      |> Map.get("tts", %{})
      |> Map.take([
        "model_id",
        "agent_output_audio_format",
        "optimize_streaming_latency",
        "stability",
        "speed",
        "similarity_boost",
        "text_normalisation_type",
        "pronunciation_dictionary_locators",
        "expressive_mode",
        "suggested_audio_tags"
      ])
      |> Map.put("voice_id", voice_id)
      |> Map.put("supported_voices", [
        %{
          "label" => name,
          "voice_id" => voice_id,
          "description" => "EarFlips voice for #{name}"
        }
      ])

    base_engine
    |> Map.take([
      "speech_engine",
      "asr",
      "turn",
      "conversation",
      "privacy",
      "call_limits",
      "language",
      "overrides"
    ])
    |> Map.put("name", "EarFlips #{name}")
    |> Map.put("tts", tts)
    |> Map.put("tags", ["earflips", "person"])
  end

  defp normalize_config(config), do: Enum.into(config, %{})

  defp req_options(config, opts) do
    config
    |> Map.get(:req_options, [])
    |> Keyword.merge(Keyword.get(opts, :req_options, []))
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(value), do: not is_nil(value)
end
