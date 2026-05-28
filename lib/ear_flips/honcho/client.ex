defmodule EarFlips.Honcho.Client do
  @moduledoc """
  Client for inspecting and bootstrapping Honcho memory.
  """

  alias EarFlips.Catalog.Person

  @app_config_key EarFlips.Honcho

  def configured?(config \\ config()) do
    config
    |> required_config_values()
    |> Enum.all?(&present?/1)
  end

  def config do
    Application.get_env(:ear_flips, @app_config_key, [])
    |> Enum.into(%{})
  end

  def inspect_person_memory(%Person{} = person, _scope, opts \\ []) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()

    with :ok <- ensure_person_peer(person),
         :ok <- ensure_configured(config),
         {:ok, master_context} <- get_peer_context(person.honcho_person_id, opts) do
      {:ok,
       %{
         master_context: master_context,
         relationship_context: :pending_peer_layout
       }}
    end
  end

  def get_peer_context(peer_id, opts \\ []) when is_binary(peer_id) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    with :ok <- ensure_configured(config) do
      config
      |> request()
      |> Req.get(Keyword.merge([url: peer_context_url(config, peer_id)], req_options))
      |> normalize_response()
    end
  end

  def get_or_create_peer(peer_id, attrs \\ %{}, opts \\ []) when is_binary(peer_id) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    body =
      %{
        id: peer_id,
        metadata: Map.get(attrs, :metadata, %{}),
        configuration: Map.get(attrs, :configuration, %{})
      }

    with :ok <- ensure_configured(config),
         :ok <- ensure_peer_id(peer_id) do
      config
      |> request()
      |> Req.post(Keyword.merge([url: peers_url(config), json: body], req_options))
      |> normalize_response()
    end
  end

  def get_or_create_session(session_id, attrs \\ %{}, opts \\ []) when is_binary(session_id) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    body =
      %{
        id: session_id,
        metadata: Map.get(attrs, :metadata, %{}),
        configuration: Map.get(attrs, :configuration, %{})
      }

    with :ok <- ensure_configured(config),
         :ok <- ensure_session_id(session_id) do
      config
      |> request()
      |> Req.post(Keyword.merge([url: sessions_url(config), json: body], req_options))
      |> normalize_response()
    end
  end

  def add_session_peers(session_id, peer_configs, opts \\ [])
      when is_binary(session_id) and is_map(peer_configs) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    with :ok <- ensure_configured(config),
         :ok <- ensure_session_id(session_id) do
      config
      |> request()
      |> Req.post(
        Keyword.merge(
          [url: session_peers_url(config, session_id), json: peer_configs],
          req_options
        )
      )
      |> normalize_response()
    end
  end

  def add_session_messages(session_id, messages, opts \\ [])
      when is_binary(session_id) and is_list(messages) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    body = %{messages: messages}

    with :ok <- ensure_configured(config),
         :ok <- ensure_session_id(session_id) do
      config
      |> request()
      |> Req.post(
        Keyword.merge([url: session_messages_url(config, session_id), json: body], req_options)
      )
      |> normalize_response()
    end
  end

  def get_session_context(session_id, params \\ %{}, opts \\ []) when is_binary(session_id) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    with :ok <- ensure_configured(config),
         :ok <- ensure_session_id(session_id) do
      config
      |> request()
      |> Req.get(
        Keyword.merge([url: session_context_url(config, session_id), params: params], req_options)
      )
      |> normalize_response()
    end
  end

  def set_peer_card(peer_id, peer_card, opts \\ [])
      when is_binary(peer_id) and is_list(peer_card) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()
    req_options = req_options(config, opts)

    with :ok <- ensure_configured(config),
         :ok <- ensure_peer_id(peer_id) do
      config
      |> request()
      |> Req.put(
        Keyword.merge(
          [url: peer_card_url(config, peer_id), json: %{peer_card: peer_card}],
          req_options
        )
      )
      |> normalize_response()
    end
  end

  defp request(config) do
    Req.new(
      auth: {:bearer, Map.get(config, :api_key)},
      headers: [{"accept", "application/json"}],
      retry: false
    )
  end

  defp normalize_response({:ok, %Req.Response{status: status, body: body}})
       when status in 200..299 do
    {:ok, body}
  end

  defp normalize_response({:ok, %Req.Response{status: status, body: body}}) do
    {:error, {:http_error, status, body}}
  end

  defp normalize_response({:error, exception}), do: {:error, {:request_failed, exception}}

  defp ensure_configured(config) do
    if configured?(config), do: :ok, else: {:error, :missing_config}
  end

  defp ensure_person_peer(%Person{honcho_person_id: honcho_person_id}) do
    if present?(honcho_person_id), do: :ok, else: {:error, :missing_honcho_person_id}
  end

  defp ensure_peer_id(peer_id) do
    if present?(peer_id), do: :ok, else: {:error, :missing_peer_id}
  end

  defp ensure_session_id(session_id) do
    if present?(session_id), do: :ok, else: {:error, :missing_session_id}
  end

  defp peer_context_url(config, peer_id) do
    base_url = config |> Map.get(:base_url) |> String.trim_trailing("/")
    workspace_id = Map.get(config, :workspace_id)

    "#{base_url}/workspaces/#{encode_path(workspace_id)}/peers/#{encode_path(peer_id)}/context"
  end

  defp peers_url(config) do
    base_url = config |> Map.get(:base_url) |> String.trim_trailing("/")
    workspace_id = Map.get(config, :workspace_id)

    "#{base_url}/workspaces/#{encode_path(workspace_id)}/peers"
  end

  defp sessions_url(config) do
    base_url = config |> Map.get(:base_url) |> String.trim_trailing("/")
    workspace_id = Map.get(config, :workspace_id)

    "#{base_url}/workspaces/#{encode_path(workspace_id)}/sessions"
  end

  defp session_peers_url(config, session_id) do
    "#{session_url(config, session_id)}/peers"
  end

  defp session_messages_url(config, session_id) do
    "#{session_url(config, session_id)}/messages"
  end

  defp session_context_url(config, session_id) do
    "#{session_url(config, session_id)}/context"
  end

  defp session_url(config, session_id) do
    base_url = config |> Map.get(:base_url) |> String.trim_trailing("/")
    workspace_id = Map.get(config, :workspace_id)

    "#{base_url}/workspaces/#{encode_path(workspace_id)}/sessions/#{encode_path(session_id)}"
  end

  defp peer_card_url(config, peer_id) do
    base_url = config |> Map.get(:base_url) |> String.trim_trailing("/")
    workspace_id = Map.get(config, :workspace_id)

    "#{base_url}/workspaces/#{encode_path(workspace_id)}/peers/#{encode_path(peer_id)}/card"
  end

  defp encode_path(value), do: value |> to_string() |> URI.encode_www_form()

  defp normalize_config(config), do: Enum.into(config, %{})

  defp req_options(config, opts) do
    config
    |> Map.get(:req_options, [])
    |> Keyword.merge(Keyword.get(opts, :req_options, []))
  end

  defp required_config_values(config) do
    config = normalize_config(config)
    [Map.get(config, :api_key), Map.get(config, :workspace_id), Map.get(config, :base_url)]
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(value), do: not is_nil(value)
end
