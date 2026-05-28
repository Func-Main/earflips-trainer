defmodule EarFlips.Voice do
  @moduledoc """
  The Voice context.
  """

  require Logger

  import Ecto.Query, warn: false
  alias EarFlips.Repo

  alias EarFlips.Accounts.Scope
  alias EarFlips.Catalog.Person
  alias EarFlips.Catalog.PersonAuthorization
  alias EarFlips.Honcho
  alias EarFlips.Voice.VoiceSession

  @doc """
  Returns the list of voice_sessions.

  ## Examples

      iex> list_voice_sessions()
      [%VoiceSession{}, ...]

  """
  def list_voice_sessions do
    VoiceSession
    |> order_by([voice_session], desc: voice_session.started_at, desc: voice_session.id)
    |> Repo.all()
  end

  def list_voice_sessions(%Scope{} = scope) do
    VoiceSession
    |> scoped_voice_sessions_query(scope)
    |> preload([:person, :user])
    |> order_by([voice_session], desc: voice_session.started_at, desc: voice_session.id)
    |> Repo.all()
  end

  @doc """
  Gets a single voice_session.

  Raises `Ecto.NoResultsError` if the Voice session does not exist.

  ## Examples

      iex> get_voice_session!(123)
      %VoiceSession{}

      iex> get_voice_session!(456)
      ** (Ecto.NoResultsError)

  """
  def get_voice_session!(id), do: Repo.get!(VoiceSession, id)

  def get_voice_session!(%Scope{} = scope, id) do
    VoiceSession
    |> scoped_voice_sessions_query(scope)
    |> preload([:person, :user])
    |> Repo.get!(id)
  end

  def get_voice_session_by_conversation_id(conversation_id) when is_binary(conversation_id) do
    Repo.get_by(VoiceSession, conversation_id: conversation_id)
  end

  @doc """
  Creates the pending Phoenix-owned voice session before the browser starts
  ElevenLabs Speech Engine.
  """
  def start_voice_session(%Scope{} = scope, %Person{} = person, mode, metadata \\ %{}) do
    with {:ok, memory} <- Honcho.Memory.prepare_voice_session(scope.user, person, mode) do
      result =
        create_voice_session(%{
          user_id: memory.user.id,
          person_id: person.id,
          mode: mode,
          status: "pending",
          honcho_session_id: memory.honcho_session_id,
          metadata: put_honcho_memory(metadata, memory.memory),
          started_at: DateTime.utc_now()
        })

      case result do
        {:ok, voice_session} ->
          Logger.info(
            "Voice session started voice_session_id=#{voice_session.id} user_id=#{memory.user.id} person_id=#{person.id} mode=#{mode} honcho_session_id=#{inspect(voice_session.honcho_session_id)} user_peer_id=#{inspect(memory.user.honcho_peer_id)}"
          )

        {:error, changeset} ->
          Logger.warning(
            "Voice session start failed user_id=#{scope.user.id} person_id=#{person.id} mode=#{mode} errors=#{inspect(changeset.errors)}"
          )
      end

      result
    end
  end

  @doc """
  Binds an ElevenLabs conversation id to a pending voice session.
  """
  def bind_conversation(%VoiceSession{} = voice_session, conversation_id)
      when is_binary(conversation_id) do
    update_voice_session(voice_session, %{conversation_id: conversation_id, status: "active"})
  end

  def finish_voice_session(%VoiceSession{} = voice_session, attrs \\ %{}) do
    update_voice_session(
      voice_session,
      Map.merge(%{status: "ended", ended_at: DateTime.utc_now()}, attrs)
    )
  end

  @doc """
  Creates a voice_session.

  ## Examples

      iex> create_voice_session(%{field: value})
      {:ok, %VoiceSession{}}

      iex> create_voice_session(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_voice_session(attrs) do
    %VoiceSession{}
    |> VoiceSession.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a voice_session.

  ## Examples

      iex> update_voice_session(voice_session, %{field: new_value})
      {:ok, %VoiceSession{}}

      iex> update_voice_session(voice_session, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_voice_session(%VoiceSession{} = voice_session, attrs) do
    voice_session
    |> VoiceSession.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a voice_session.

  ## Examples

      iex> delete_voice_session(voice_session)
      {:ok, %VoiceSession{}}

      iex> delete_voice_session(voice_session)
      {:error, %Ecto.Changeset{}}

  """
  def delete_voice_session(%VoiceSession{} = voice_session) do
    Repo.delete(voice_session)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking voice_session changes.

  ## Examples

      iex> change_voice_session(voice_session)
      %Ecto.Changeset{data: %VoiceSession{}}

  """
  def change_voice_session(%VoiceSession{} = voice_session, attrs \\ %{}) do
    VoiceSession.changeset(voice_session, attrs)
  end

  defp put_honcho_memory(metadata, nil), do: metadata

  defp put_honcho_memory(metadata, memory) when is_map(metadata) and is_map(memory) do
    honcho_metadata =
      metadata
      |> Map.get("honcho", %{})
      |> Map.put("memory", stringify_keys(memory))

    Map.put(metadata, "honcho", honcho_metadata)
  end

  defp stringify_keys(value) when is_map(value) do
    Map.new(value, fn {key, map_value} -> {to_string(key), stringify_keys(map_value)} end)
  end

  defp stringify_keys(value) when is_list(value), do: Enum.map(value, &stringify_keys/1)
  defp stringify_keys(value), do: value

  defp scoped_voice_sessions_query(query, %Scope{} = scope) do
    if Scope.super_admin?(scope) do
      query
    else
      from voice_session in query,
        left_join: authorization in PersonAuthorization,
        on:
          authorization.person_id == voice_session.person_id and
            authorization.user_id == ^Scope.user_id(scope),
        where:
          voice_session.user_id == ^Scope.user_id(scope) or
            not is_nil(authorization.id)
    end
  end
end
