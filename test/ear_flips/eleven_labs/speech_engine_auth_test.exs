defmodule EarFlips.ElevenLabs.SpeechEngineAuthTest do
  use ExUnit.Case, async: true

  alias EarFlips.ElevenLabs.SpeechEngineAuth

  @api_key "eleven-key"
  @now 1_800_000_000

  test "verify_header accepts ElevenLabs Speech Engine JWTs" do
    token = signed_token(@api_key, %{"iat" => @now, "exp" => @now + 60})

    assert SpeechEngineAuth.verify_header("Bearer #{token}", @api_key, now: @now) == :ok
  end

  test "verify_header rejects invalid signatures" do
    token = signed_token("other-key", %{"iat" => @now, "exp" => @now + 60})

    assert SpeechEngineAuth.verify_header("Bearer #{token}", @api_key, now: @now) ==
             {:error, :invalid_signature}
  end

  test "verify_header rejects expired tokens" do
    token = signed_token(@api_key, %{"iat" => @now - 120, "exp" => @now - 61})

    assert SpeechEngineAuth.verify_header("Bearer #{token}", @api_key, now: @now) ==
             {:error, :expired_token}
  end

  defp signed_token(api_key, extra_payload) do
    header = %{"alg" => "HS256", "typ" => "JWT"}

    payload =
      Map.merge(
        %{
          "iss" => "https://api.elevenlabs.io/convai/speech-engine",
          "sub" => "convai_speech_engine_upstream"
        },
        extra_payload
      )

    header_b64 = encode_part(header)
    payload_b64 = encode_part(payload)
    secret = :crypto.hash(:sha256, api_key)

    signature =
      :crypto.mac(:hmac, :sha256, secret, "#{header_b64}.#{payload_b64}")
      |> Base.url_encode64(padding: false)

    "#{header_b64}.#{payload_b64}.#{signature}"
  end

  defp encode_part(payload) do
    payload
    |> Jason.encode!()
    |> Base.url_encode64(padding: false)
  end
end
