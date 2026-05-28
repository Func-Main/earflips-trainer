defmodule EarFlips.VoiceTest do
  use EarFlips.DataCase

  alias EarFlips.Voice

  describe "voice_sessions" do
    alias EarFlips.Voice.VoiceSession

    import EarFlips.AccountsFixtures
    import EarFlips.CatalogFixtures
    import EarFlips.VoiceFixtures

    @invalid_attrs %{
      status: nil,
      mode: nil,
      started_at: nil,
      metadata: nil,
      conversation_id: nil,
      honcho_session_id: nil,
      transcript: nil,
      ended_at: nil,
      user_id: nil,
      person_id: nil
    }

    test "list_voice_sessions/0 returns all voice_sessions" do
      voice_session = voice_session_fixture()
      assert Voice.list_voice_sessions() == [voice_session]
    end

    test "list_voice_sessions/1 returns scoped voice_sessions" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      voice_session = voice_session_fixture(%{user_id: scope.user.id, person_id: person.id})
      _other_voice_session = voice_session_fixture()

      assert Voice.list_voice_sessions(scope) == [
               EarFlips.Repo.preload(voice_session, [:person, :user])
             ]
    end

    test "list_voice_sessions/1 returns all voice_sessions for super admins" do
      super_admin_scope = super_admin_scope_fixture()
      voice_session = voice_session_fixture()
      other_voice_session = voice_session_fixture()

      assert Enum.sort_by(Voice.list_voice_sessions(super_admin_scope), & &1.id) ==
               Enum.sort_by(
                 [
                   EarFlips.Repo.preload(other_voice_session, [:person, :user]),
                   EarFlips.Repo.preload(voice_session, [:person, :user])
                 ],
                 & &1.id
               )
    end

    test "get_voice_session!/1 returns the voice_session with given id" do
      voice_session = voice_session_fixture()
      assert Voice.get_voice_session!(voice_session.id) == voice_session
    end

    test "create_voice_session/1 with valid data creates a voice_session" do
      scope = user_scope_fixture()
      person = person_fixture(scope)

      valid_attrs = %{
        status: "pending",
        mode: "author",
        started_at: ~U[2026-05-24 20:35:00.000000Z],
        metadata: %{},
        conversation_id: "some conversation_id",
        honcho_session_id: "some honcho_session_id",
        transcript: %{},
        ended_at: ~U[2026-05-24 20:35:00.000000Z],
        user_id: scope.user.id,
        person_id: person.id
      }

      assert {:ok, %VoiceSession{} = voice_session} = Voice.create_voice_session(valid_attrs)
      assert voice_session.status == "pending"
      assert voice_session.mode == "author"
      assert voice_session.started_at == ~U[2026-05-24 20:35:00.000000Z]
      assert voice_session.metadata == %{}
      assert voice_session.conversation_id == "some conversation_id"
      assert voice_session.honcho_session_id == "some honcho_session_id"
      assert voice_session.transcript == %{}
      assert voice_session.ended_at == ~U[2026-05-24 20:35:00.000000Z]
    end

    test "create_voice_session/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Voice.create_voice_session(@invalid_attrs)
    end

    test "update_voice_session/2 with valid data updates the voice_session" do
      voice_session = voice_session_fixture()

      update_attrs = %{
        status: "active",
        mode: "test",
        started_at: ~U[2026-05-25 20:35:00.000000Z],
        metadata: %{},
        conversation_id: "some updated conversation_id",
        honcho_session_id: "some updated honcho_session_id",
        transcript: %{},
        ended_at: ~U[2026-05-25 20:35:00.000000Z]
      }

      assert {:ok, %VoiceSession{} = voice_session} =
               Voice.update_voice_session(voice_session, update_attrs)

      assert voice_session.status == "active"
      assert voice_session.mode == "test"
      assert voice_session.started_at == ~U[2026-05-25 20:35:00.000000Z]
      assert voice_session.metadata == %{}
      assert voice_session.conversation_id == "some updated conversation_id"
      assert voice_session.honcho_session_id == "some updated honcho_session_id"
      assert voice_session.transcript == %{}
      assert voice_session.ended_at == ~U[2026-05-25 20:35:00.000000Z]
    end

    test "update_voice_session/2 with invalid data returns error changeset" do
      voice_session = voice_session_fixture()

      assert {:error, %Ecto.Changeset{}} =
               Voice.update_voice_session(voice_session, @invalid_attrs)

      assert voice_session == Voice.get_voice_session!(voice_session.id)
    end

    test "delete_voice_session/1 deletes the voice_session" do
      voice_session = voice_session_fixture()
      assert {:ok, %VoiceSession{}} = Voice.delete_voice_session(voice_session)
      assert_raise Ecto.NoResultsError, fn -> Voice.get_voice_session!(voice_session.id) end
    end

    test "change_voice_session/1 returns a voice_session changeset" do
      voice_session = voice_session_fixture()
      assert %Ecto.Changeset{} = Voice.change_voice_session(voice_session)
    end

    test "start_voice_session/4 skips Honcho bootstrap when Honcho is not configured" do
      scope = user_scope_fixture()
      person = person_fixture(scope, %{honcho_person_id: "abi"})

      original_config = Application.get_env(:ear_flips, EarFlips.Honcho)

      Application.put_env(:ear_flips, EarFlips.Honcho,
        api_key: nil,
        workspace_id: nil,
        base_url: nil
      )

      on_exit(fn ->
        Application.put_env(:ear_flips, EarFlips.Honcho, original_config)
      end)

      assert {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")
      assert voice_session.honcho_session_id == nil
    end

    test "start_voice_session/4 creates user peer and Honcho session for test mode" do
      scope = user_scope_fixture()
      person = person_fixture(scope, %{honcho_person_id: "abi"})

      plug = fn conn ->
        case {conn.method, conn.request_path} do
          {"POST", "/v3/workspaces/workspace-1/peers"} ->
            assert Jason.decode!(Req.Test.raw_body(conn))["id"] == "user_#{scope.user.id}"
            Req.Test.json(conn, %{"id" => "user_#{scope.user.id}"})

          {"POST", "/v3/workspaces/workspace-1/sessions"} ->
            body = Jason.decode!(Req.Test.raw_body(conn))
            assert body["id"] == "voice_user_#{scope.user.id}_person_#{person.id}"
            Req.Test.json(conn, %{"id" => body["id"]})

          {"POST", path} ->
            assert path ==
                     "/v3/workspaces/workspace-1/sessions/voice_user_#{scope.user.id}_person_#{person.id}/peers"

            assert Jason.decode!(Req.Test.raw_body(conn)) == %{
                     "user_#{scope.user.id}" => %{"observe_others" => true},
                     "abi" => %{"observe_others" => true}
                   }

            Req.Test.json(conn, %{"ok" => true})

          {"GET", "/v3/workspaces/workspace-1/peers/abi/context"} ->
            Req.Test.json(conn, %{"peer_card" => ["Name: Abi"], "representation" => "Abi cached."})

          {"GET", path} ->
            assert path ==
                     "/v3/workspaces/workspace-1/sessions/voice_user_#{scope.user.id}_person_#{person.id}/context"

            Req.Test.json(conn, %{"summary" => "Relationship cached."})
        end
      end

      original_config = Application.get_env(:ear_flips, EarFlips.Honcho)

      Application.put_env(:ear_flips, EarFlips.Honcho,
        api_key: "honcho-key",
        workspace_id: "workspace-1",
        base_url: "https://api.honcho.test/v3",
        req_options: [plug: plug]
      )

      on_exit(fn ->
        Application.put_env(:ear_flips, EarFlips.Honcho, original_config)
      end)

      assert {:ok, voice_session} = Voice.start_voice_session(scope, person, "test")
      assert voice_session.honcho_session_id == "voice_user_#{scope.user.id}_person_#{person.id}"

      assert voice_session.metadata["honcho"]["memory"]["master_context"]["representation"] ==
               "Abi cached."

      assert voice_session.metadata["honcho"]["memory"]["relationship_context"]["summary"] ==
               "Relationship cached."

      assert EarFlips.Accounts.get_user!(scope.user.id).honcho_peer_id == "user_#{scope.user.id}"
    end

    test "start_voice_session/4 keeps author mode separate from relationship memory" do
      scope = user_scope_fixture()
      person = person_fixture(scope, %{honcho_person_id: "abi"})

      assert {:ok, voice_session} = Voice.start_voice_session(scope, person, "author")
      assert voice_session.honcho_session_id == nil
    end
  end
end
