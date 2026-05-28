defmodule EarFlips.Honcho.ClientTest do
  use ExUnit.Case, async: true

  alias EarFlips.Catalog.Person
  alias EarFlips.Honcho.Client

  @config %{
    api_key: "honcho-key",
    workspace_id: "workspace-1",
    base_url: "https://api.honcho.test/v3"
  }

  test "inspect_person_memory requires Honcho config" do
    person = %Person{honcho_person_id: "peer-1"}

    assert Client.inspect_person_memory(person, nil,
             config: %{
               api_key: nil,
               workspace_id: "workspace-1",
               base_url: "https://example.test"
             }
           ) == {:error, :missing_config}
  end

  test "inspect_person_memory requires a person Honcho peer ID" do
    person = %Person{honcho_person_id: nil}

    assert Client.inspect_person_memory(person, nil, config: @config) ==
             {:error, :missing_honcho_person_id}
  end

  test "get_peer_context fetches Honcho peer context" do
    plug = fn conn ->
      assert conn.method == "GET"
      assert conn.request_path == "/v3/workspaces/workspace-1/peers/peer-1/context"
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer honcho-key"]

      Req.Test.json(conn, %{"context" => "Abi remembers the important bit."})
    end

    assert Client.get_peer_context("peer-1", config: @config, req_options: [plug: plug]) ==
             {:ok, %{"context" => "Abi remembers the important bit."}}
  end

  test "get_peer_context returns http errors" do
    plug = fn conn ->
      conn
      |> Plug.Conn.put_status(404)
      |> Req.Test.json(%{"error" => "not found"})
    end

    assert Client.get_peer_context("missing-peer", config: @config, req_options: [plug: plug]) ==
             {:error, {:http_error, 404, %{"error" => "not found"}}}
  end

  test "get_or_create_peer posts peer creation params" do
    plug = fn conn ->
      assert conn.method == "POST"
      assert conn.request_path == "/v3/workspaces/workspace-1/peers"
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer honcho-key"]

      assert Jason.decode!(Req.Test.raw_body(conn)) == %{
               "id" => "abi",
               "metadata" => %{"person_slug" => "abi"},
               "configuration" => %{}
             }

      Req.Test.json(conn, %{
        "id" => "abi",
        "workspace_id" => "workspace-1",
        "metadata" => %{"person_slug" => "abi"},
        "configuration" => %{}
      })
    end

    assert Client.get_or_create_peer("abi", %{metadata: %{person_slug: "abi"}},
             config: @config,
             req_options: [plug: plug]
           ) ==
             {:ok,
              %{
                "id" => "abi",
                "workspace_id" => "workspace-1",
                "metadata" => %{"person_slug" => "abi"},
                "configuration" => %{}
              }}
  end

  test "set_peer_card replaces the Honcho peer card" do
    plug = fn conn ->
      assert conn.method == "PUT"
      assert conn.request_path == "/v3/workspaces/workspace-1/peers/abi/card"
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer honcho-key"]

      assert Jason.decode!(Req.Test.raw_body(conn)) == %{
               "peer_card" => [
                 "Name: Abi",
                 "TRAIT: Warm, direct, and playful"
               ]
             }

      Req.Test.json(conn, %{
        "peer_card" => [
          "Name: Abi",
          "TRAIT: Warm, direct, and playful"
        ]
      })
    end

    assert Client.set_peer_card(
             "abi",
             ["Name: Abi", "TRAIT: Warm, direct, and playful"],
             config: @config,
             req_options: [plug: plug]
           ) ==
             {:ok,
              %{
                "peer_card" => [
                  "Name: Abi",
                  "TRAIT: Warm, direct, and playful"
                ]
              }}
  end

  test "get_or_create_session posts session creation params" do
    plug = fn conn ->
      assert conn.method == "POST"
      assert conn.request_path == "/v3/workspaces/workspace-1/sessions"
      assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer honcho-key"]

      assert Jason.decode!(Req.Test.raw_body(conn)) == %{
               "id" => "voice-session-1",
               "metadata" => %{"voice_session_id" => "voice-session-1"},
               "configuration" => %{}
             }

      Req.Test.json(conn, %{
        "id" => "voice-session-1",
        "workspace_id" => "workspace-1",
        "metadata" => %{"voice_session_id" => "voice-session-1"}
      })
    end

    assert Client.get_or_create_session(
             "voice-session-1",
             %{metadata: %{voice_session_id: "voice-session-1"}},
             config: @config,
             req_options: [plug: plug]
           ) ==
             {:ok,
              %{
                "id" => "voice-session-1",
                "workspace_id" => "workspace-1",
                "metadata" => %{"voice_session_id" => "voice-session-1"}
              }}
  end

  test "add_session_peers posts peer configuration for a session" do
    plug = fn conn ->
      assert conn.method == "POST"
      assert conn.request_path == "/v3/workspaces/workspace-1/sessions/session-1/peers"

      assert Jason.decode!(Req.Test.raw_body(conn)) == %{
               "user-1" => %{"observe_others" => true},
               "abi" => %{"observe_others" => true}
             }

      Req.Test.json(conn, %{"ok" => true})
    end

    assert Client.add_session_peers(
             "session-1",
             %{
               "user-1" => %{observe_others: true},
               "abi" => %{observe_others: true}
             },
             config: @config,
             req_options: [plug: plug]
           ) == {:ok, %{"ok" => true}}
  end

  test "add_session_messages posts attributed messages for a session" do
    plug = fn conn ->
      assert conn.method == "POST"
      assert conn.request_path == "/v3/workspaces/workspace-1/sessions/session-1/messages"

      assert Jason.decode!(Req.Test.raw_body(conn)) == %{
               "messages" => [
                 %{"peer_id" => "user-1", "content" => "Hello Abi."},
                 %{"peer_id" => "abi", "content" => "Hi there."}
               ]
             }

      Req.Test.json(conn, %{"created" => 2})
    end

    assert Client.add_session_messages(
             "session-1",
             [
               %{peer_id: "user-1", content: "Hello Abi."},
               %{peer_id: "abi", content: "Hi there."}
             ],
             config: @config,
             req_options: [plug: plug]
           ) == {:ok, %{"created" => 2}}
  end

  test "get_session_context fetches relationship context" do
    plug = fn conn ->
      assert conn.method == "GET"
      assert conn.request_path == "/v3/workspaces/workspace-1/sessions/session-1/context"
      assert conn.query_string == "summary=true"

      Req.Test.json(conn, %{"summary" => "Abi and the user have met."})
    end

    assert Client.get_session_context(
             "session-1",
             %{summary: true},
             config: @config,
             req_options: [plug: plug]
           ) == {:ok, %{"summary" => "Abi and the user have met."}}
  end
end
