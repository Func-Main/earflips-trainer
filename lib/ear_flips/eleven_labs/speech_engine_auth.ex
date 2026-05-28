defmodule EarFlips.ElevenLabs.SpeechEngineAuth do
  @moduledoc """
  Verifies ElevenLabs Speech Engine WebSocket upgrade requests.

  ElevenLabs signs the `X-Elevenlabs-Speech-Engine-Authorization` JWT with
  HS256, using the SHA-256 hash of the ElevenLabs API key as the HMAC secret.
  """

  @header "x-elevenlabs-speech-engine-authorization"
  @issuer "https://api.elevenlabs.io/convai/speech-engine"
  @subject "convai_speech_engine_upstream"
  @leeway_seconds 60

  def verify_conn(conn, opts \\ []) do
    api_key = opts |> Keyword.get(:api_key, config_api_key()) |> normalize_api_key()
    header = conn |> Plug.Conn.get_req_header(@header) |> List.first()

    verify_header(header, api_key, opts)
  end

  def verify_header(_header, nil, _opts), do: {:error, :missing_api_key}
  def verify_header(nil, _api_key, _opts), do: {:error, :missing_authorization_header}

  def verify_header(header, api_key, opts) when is_binary(header) and is_binary(api_key) do
    now = Keyword.get(opts, :now, System.system_time(:second))

    with {:ok, token} <- bearer_token(header),
         {:ok, header_b64, payload_b64, signature_b64} <- split_token(token),
         {:ok, _header} <- decode_json_part(header_b64),
         {:ok, payload} <- decode_json_part(payload_b64),
         :ok <- verify_signature(header_b64, payload_b64, signature_b64, api_key),
         :ok <- verify_claims(payload, now) do
      :ok
    end
  end

  defp bearer_token(header) do
    header = String.trim(header)

    token =
      if String.starts_with?(String.downcase(header), "bearer ") do
        header |> String.slice(7..-1//1) |> String.trim()
      else
        header
      end

    if token == "", do: {:error, :invalid_token}, else: {:ok, token}
  end

  defp split_token(token) do
    case String.split(token, ".") do
      [header_b64, payload_b64, signature_b64] ->
        {:ok, header_b64, payload_b64, signature_b64}

      _ ->
        {:error, :invalid_token}
    end
  end

  defp decode_json_part(part) do
    with {:ok, json} <- base64url_decode(part),
         {:ok, decoded} <- Jason.decode(json) do
      {:ok, decoded}
    else
      _ -> {:error, :invalid_token}
    end
  end

  defp verify_signature(header_b64, payload_b64, signature_b64, api_key) do
    secret = :crypto.hash(:sha256, String.trim(api_key))
    signing_input = "#{header_b64}.#{payload_b64}"
    expected = :crypto.mac(:hmac, :sha256, secret, signing_input)

    with {:ok, actual} <- base64url_decode(signature_b64) do
      if byte_size(actual) == byte_size(expected) and Plug.Crypto.secure_compare(actual, expected) do
        :ok
      else
        {:error, :invalid_signature}
      end
    end
  end

  defp verify_claims(payload, now) do
    cond do
      payload["iss"] != @issuer ->
        {:error, :invalid_issuer}

      payload["sub"] != @subject ->
        {:error, :invalid_subject}

      not is_integer(payload["exp"]) ->
        {:error, :missing_exp}

      not is_integer(payload["iat"]) ->
        {:error, :missing_iat}

      payload["exp"] + @leeway_seconds < now ->
        {:error, :expired_token}

      payload["iat"] - @leeway_seconds > now ->
        {:error, :future_iat}

      true ->
        :ok
    end
  end

  defp base64url_decode(part) do
    part
    |> String.replace("-", "+")
    |> String.replace("_", "/")
    |> Base.decode64(padding: false)
  end

  defp config_api_key do
    :ear_flips
    |> Application.get_env(EarFlips.ElevenLabs, [])
    |> Keyword.get(:api_key)
  end

  defp normalize_api_key(value) when is_binary(value) do
    if String.trim(value) == "", do: nil, else: value
  end

  defp normalize_api_key(_value), do: nil
end
