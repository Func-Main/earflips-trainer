defmodule EarFlipsWeb.ElevenLabsSpeechEngineController do
  use EarFlipsWeb, :controller

  alias EarFlips.ElevenLabs.SpeechEngineAuth
  alias EarFlipsWeb.ElevenLabsSpeechEngineSocket

  def connect(conn, params) do
    case SpeechEngineAuth.verify_conn(conn) do
      :ok ->
        conn
        |> WebSockAdapter.upgrade(ElevenLabsSpeechEngineSocket, params, timeout: :infinity)
        |> halt()

      {:error, reason} ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "invalid_speech_engine_authorization", reason: reason})
        |> halt()
    end
  end
end
