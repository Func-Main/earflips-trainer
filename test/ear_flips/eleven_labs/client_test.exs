defmodule EarFlips.ElevenLabs.ClientTest do
  use ExUnit.Case, async: true

  alias EarFlips.ElevenLabs.Client

  @config %{
    api_key: "eleven-key",
    speech_engine_id: "seng_123",
    base_url: "https://api.elevenlabs.test/v1"
  }

  test "get_conversation_token requires ElevenLabs config" do
    assert Client.get_conversation_token(
             config: %{
               api_key: nil,
               speech_engine_id: "seng_123",
               base_url: "https://example.test"
             }
           ) == {:error, :missing_config}
  end

  test "get_conversation_token fetches a WebRTC token" do
    plug = fn conn ->
      assert conn.method == "GET"
      assert conn.request_path == "/v1/convai/conversation/token"
      assert conn.query_params == %{"agent_id" => "seng_123"}
      assert Plug.Conn.get_req_header(conn, "xi-api-key") == ["eleven-key"]

      Req.Test.json(conn, %{"token" => "conversation-token"})
    end

    assert Client.get_conversation_token(config: @config, req_options: [plug: plug]) ==
             {:ok, "conversation-token"}
  end

  test "get_conversation_token can use a per-person Speech Engine" do
    plug = fn conn ->
      assert conn.method == "GET"
      assert conn.request_path == "/v1/convai/conversation/token"
      assert conn.query_params == %{"agent_id" => "seng_person"}

      Req.Test.json(conn, %{"token" => "conversation-token"})
    end

    assert Client.get_conversation_token(
             config: @config,
             speech_engine_id: "seng_person",
             req_options: [plug: plug]
           ) == {:ok, "conversation-token"}
  end

  test "create_person_speech_engine clones the configured Speech Engine with the person voice" do
    plug = fn
      %{method: "GET", request_path: "/v1/speech-engine/seng_123"} = conn ->
        Req.Test.json(conn, %{
          "speech_engine" => %{"ws_url" => "wss://example.test/ws"},
          "asr" => %{"quality" => "high"},
          "tts" => %{
            "model_id" => "eleven_flash_v2",
            "agent_output_audio_format" => "pcm_16000",
            "optimize_streaming_latency" => "3",
            "stability" => 0.5,
            "speed" => 1.0,
            "similarity_boost" => 0.8
          },
          "turn" => %{"turn_timeout" => 7.0},
          "conversation" => %{"max_duration_seconds" => 600},
          "privacy" => %{"record_voice" => true},
          "call_limits" => %{"daily_limit" => 100_000},
          "language" => "en",
          "overrides" => %{"first_message" => false}
        })

      %{method: "POST", request_path: "/v1/speech-engine"} = conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        payload = Jason.decode!(body)

        assert payload["name"] == "EarFlips Abi"
        assert payload["speech_engine"] == %{"ws_url" => "wss://example.test/ws"}
        assert payload["tts"]["voice_id"] == "voice_abi"

        assert payload["tts"]["supported_voices"] == [
                 %{
                   "label" => "Abi",
                   "voice_id" => "voice_abi",
                   "description" => "EarFlips voice for Abi"
                 }
               ]

        Req.Test.json(conn, %{"speech_engine_id" => "seng_abi"})
    end

    assert Client.create_person_speech_engine("Abi", "voice_abi",
             config: @config,
             req_options: [plug: plug]
           ) == {:ok, "seng_abi"}
  end
end
