defmodule EarFlips.Honcho.Memory do
  @moduledoc """
  Orchestrates Honcho relationship memory for voice sessions.

  Author mode intentionally does not write relationship memory. Test mode uses
  the local app user as one Honcho peer and the selected person as the other.
  """

  require Logger

  alias EarFlips.Accounts
  alias EarFlips.Accounts.User
  alias EarFlips.Catalog.Person
  alias EarFlips.Honcho.Client
  alias EarFlips.Voice.VoiceSession

  def prepare_voice_session(user, person, mode, opts \\ [])

  def prepare_voice_session(%User{} = user, %Person{} = person, "test", opts) do
    if Client.configured?(Keyword.get(opts, :config, Client.config())) do
      prepare_configured_voice_session(user, person, opts)
    else
      Logger.warning(
        "Honcho voice session prepare skipped user_id=#{user.id} person_id=#{person.id} mode=test reason=:missing_config"
      )

      {:ok, %{user: user, honcho_session_id: nil, memory: nil}}
    end
  end

  def prepare_voice_session(%User{} = user, %Person{} = person, _mode, opts) do
    memory =
      if Client.configured?(Keyword.get(opts, :config, Client.config())) do
        master_memory(person, opts)
      else
        nil
      end

    Logger.info(
      "Honcho relationship memory skipped user_id=#{user.id} person_id=#{person.id} mode=author"
    )

    {:ok, %{user: user, honcho_session_id: nil, memory: memory}}
  end

  defp prepare_configured_voice_session(%User{} = user, %Person{} = person, opts) do
    Logger.info(
      "Honcho voice session prepare started user_id=#{user.id} person_id=#{person.id} person_peer_id=#{inspect(person.honcho_person_id)}"
    )

    with :ok <- ensure_person_peer(person),
         {:ok, user} <- ensure_user_peer(user, opts),
         session_id = voice_session_honcho_id(user, person),
         {:ok, session} <- create_session(session_id, user, person, opts),
         {:ok, _peers} <-
           add_session_peers(session_id, user.honcho_peer_id, person.honcho_person_id, opts) do
      honcho_session_id = response_id(session, session_id)

      Logger.info(
        "Honcho voice session prepared user_id=#{user.id} user_peer_id=#{user.honcho_peer_id} person_id=#{person.id} person_peer_id=#{person.honcho_person_id} honcho_session_id=#{honcho_session_id}"
      )

      {:ok,
       %{
         user: user,
         honcho_session_id: honcho_session_id,
         memory: voice_memory(person, honcho_session_id, opts)
       }}
    else
      {:error, reason} ->
        Logger.warning(
          "Honcho voice session prepare skipped user_id=#{user.id} person_id=#{person.id} reason=#{inspect(reason)}"
        )

        {:ok, %{user: user, honcho_session_id: nil, memory: memory_warning(reason)}}
    end
  end

  defp voice_memory(%Person{} = person, session_id, opts) do
    person
    |> master_memory(opts)
    |> Map.put(:relationship_context, session_memory(session_id, opts))
  end

  defp master_memory(%Person{} = person, opts) do
    case ensure_person_peer(person) do
      :ok ->
        case Client.get_peer_context(person.honcho_person_id, opts) do
          {:ok, context} -> %{master_context: context}
          {:error, reason} -> memory_warning(reason)
        end

      {:error, reason} ->
        memory_warning(reason)
    end
  end

  defp session_memory(session_id, opts) do
    case Client.get_session_context(session_id, %{}, opts) do
      {:ok, context} -> context
      {:error, reason} -> %{warning: inspect(reason)}
    end
  end

  defp memory_warning(reason), do: %{master_context: %{warning: inspect(reason)}}

  def enqueue_turn_write(%VoiceSession{} = voice_session, role, content)
      when role in [:user, :assistant] and is_binary(content) do
    text = String.trim(content)

    cond do
      text == "" ->
        :ok

      voice_session.mode != "test" ->
        :ok

      is_nil(voice_session.honcho_session_id) ->
        :ok

      Application.get_env(:ear_flips, :honcho_memory_writer, :async) == :sync ->
        write_turn(voice_session, role, text)
        :ok

      true ->
        case Task.Supervisor.start_child(EarFlips.Honcho.MemoryTaskSupervisor, fn ->
               write_turn(voice_session, role, text)
             end) do
          {:ok, _pid} ->
            :ok

          {:error, reason} ->
            Logger.warning(
              "Honcho memory task start failed voice_session_id=#{voice_session.id} reason=#{inspect(reason)}"
            )

            :ok
        end
    end
  end

  def enqueue_turn_write(_voice_session, _role, _content), do: :ok

  def write_turn(%VoiceSession{} = voice_session, role, content)
      when role in [:user, :assistant] and is_binary(content) do
    voice_session = EarFlips.Repo.preload(voice_session, [:person, :user])

    with :ok <- ensure_test_session(voice_session),
         {:ok, peer_id} <- peer_id_for_role(voice_session, role),
         {:ok, _response} <-
           Client.add_session_messages(voice_session.honcho_session_id, [
             %{
               peer_id: peer_id,
               content: content
             }
           ]) do
      :ok
    else
      {:error, reason} ->
        Logger.warning(
          "Honcho memory write failed voice_session_id=#{voice_session.id} role=#{role} reason=#{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  def relationship_context(%User{} = user, %Person{} = person, opts \\ []) do
    with :ok <- ensure_person_peer(person),
         {:ok, user} <- ensure_user_peer(user, opts),
         session_id = voice_session_honcho_id(user, person),
         {:ok, context} <- Client.get_session_context(session_id, %{}, opts) do
      {:ok,
       %{
         user: user,
         honcho_session_id: session_id,
         context: context
       }}
    end
  end

  def relationship_session_id(%User{} = user, %Person{} = person) do
    voice_session_honcho_id(user, person)
  end

  defp ensure_user_peer(%User{honcho_peer_id: honcho_peer_id} = user, _opts)
       when is_binary(honcho_peer_id) and honcho_peer_id != "" do
    Logger.info("Honcho user peer reused user_id=#{user.id} user_peer_id=#{honcho_peer_id}")

    {:ok, user}
  end

  defp ensure_user_peer(%User{} = user, opts) do
    peer_id = default_user_peer_id(user)

    attrs = %{
      metadata: %{
        source: "ear_flips_user",
        user_id: user.id,
        email: user.email
      }
    }

    with {:ok, peer} <- Client.get_or_create_peer(peer_id, attrs, opts),
         honcho_peer_id = response_id(peer, peer_id),
         {:ok, user} <- Accounts.update_user_honcho_peer(user, honcho_peer_id) do
      Logger.info("Honcho user peer stored user_id=#{user.id} user_peer_id=#{honcho_peer_id}")

      {:ok, user}
    end
  end

  defp create_session(session_id, %User{} = user, %Person{} = person, opts) do
    Client.get_or_create_session(
      session_id,
      %{
        metadata: %{
          source: "ear_flips_voice_test",
          user_id: user.id,
          person_id: person.id,
          person_slug: person.slug
        }
      },
      opts
    )
  end

  defp add_session_peers(session_id, user_peer_id, person_peer_id, opts) do
    Client.add_session_peers(
      session_id,
      %{
        user_peer_id => %{observe_others: true},
        person_peer_id => %{observe_others: true}
      },
      opts
    )
  end

  defp ensure_test_session(%VoiceSession{mode: "test", honcho_session_id: session_id})
       when is_binary(session_id) and session_id != "" do
    :ok
  end

  defp ensure_test_session(%VoiceSession{mode: mode}),
    do: {:error, {:not_relationship_session, mode}}

  defp peer_id_for_role(%VoiceSession{user: %User{honcho_peer_id: peer_id}}, :user)
       when is_binary(peer_id) and peer_id != "" do
    {:ok, peer_id}
  end

  defp peer_id_for_role(%VoiceSession{person: %Person{honcho_person_id: peer_id}}, :assistant)
       when is_binary(peer_id) and peer_id != "" do
    {:ok, peer_id}
  end

  defp peer_id_for_role(_voice_session, role), do: {:error, {:missing_peer_id, role}}

  defp ensure_person_peer(%Person{honcho_person_id: honcho_person_id})
       when is_binary(honcho_person_id) and honcho_person_id != "" do
    :ok
  end

  defp ensure_person_peer(%Person{}), do: {:error, :missing_honcho_person_id}

  defp response_id(response, fallback) when is_map(response) do
    Map.get(response, "id") || Map.get(response, :id) || fallback
  end

  defp voice_session_honcho_id(%User{} = user, %Person{} = person) do
    "voice_user_#{user.id}_person_#{person.id}"
  end

  defp default_user_peer_id(%User{id: id}), do: "user_#{id}"
end
