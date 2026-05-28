defmodule EarFlips.VoiceFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `EarFlips.Voice` context.
  """

  @doc """
  Generate a voice_session.
  """
  def voice_session_fixture(attrs \\ %{}) do
    scope = EarFlips.AccountsFixtures.user_scope_fixture()
    person = EarFlips.CatalogFixtures.person_fixture(scope)

    {:ok, voice_session} =
      attrs
      |> Enum.into(%{
        conversation_id: "conversation-#{System.unique_integer([:positive])}",
        metadata: %{},
        mode: "author",
        person_id: person.id,
        started_at: ~U[2026-05-24 20:35:00.000000Z],
        status: "pending",
        transcript: %{},
        user_id: scope.user.id
      })
      |> EarFlips.Voice.create_voice_session()

    voice_session
  end
end
