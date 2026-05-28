defmodule EarFlipsWeb.ElevenLabsSpeechEngineControllerTest do
  use EarFlipsWeb.ConnCase, async: false

  setup do
    original_config = Application.get_env(:ear_flips, EarFlips.ElevenLabs)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.ElevenLabs, original_config)
    end)
  end

  test "GET /ws/elevenlabs/speech-engine rejects missing Speech Engine auth", %{conn: conn} do
    Application.put_env(:ear_flips, EarFlips.ElevenLabs, api_key: "eleven-key")

    conn = get(conn, ~p"/ws/elevenlabs/speech-engine")

    assert json_response(conn, 401) == %{
             "error" => "invalid_speech_engine_authorization",
             "reason" => "missing_authorization_header"
           }
  end
end
