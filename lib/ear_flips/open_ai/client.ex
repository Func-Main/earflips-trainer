defmodule EarFlips.OpenAI.Client do
  @moduledoc """
  Thin OpenAI wrapper backed by ReqLLM.
  """

  @app_config_key EarFlips.OpenAI
  @default_base_url "https://api.openai.com/v1"
  @default_max_tokens 320
  @default_reasoning_effort :minimal

  def configured?(config \\ config()) do
    config
    |> required_config_values()
    |> Enum.all?(&present?/1)
  end

  def config do
    Application.get_env(:ear_flips, @app_config_key, [])
    |> Enum.into(%{})
  end

  def generate_text(instructions, input, opts \\ [])
      when is_binary(instructions) and is_binary(input) do
    with {:ok, response} <- generate_response(instructions, input, opts),
         {:ok, text} <- response_text(response) do
      {:ok, text}
    end
  end

  def generate_response(instructions, input, opts \\ [])
      when is_binary(instructions) and is_binary(input) do
    config = opts |> Keyword.get(:config, config()) |> normalize_config()

    with :ok <- ensure_configured(config),
         {:ok, response} <-
           generator(config).(
             model_spec(config),
             messages(instructions, input),
             generation_options(config, opts)
           ),
         {:ok, _text} <- response_text(response) do
      {:ok, response}
    end
  end

  def response_text(response), do: extract_text(response)

  def response_id(%ReqLLM.Response{id: id}) when is_binary(id) do
    id = String.trim(id)

    if id in ["", "unknown"] do
      nil
    else
      id
    end
  end

  def response_id(_response), do: nil

  def finish_reason(%ReqLLM.Response{} = response), do: ReqLLM.Response.finish_reason(response)
  def finish_reason(_response), do: nil

  defp messages(instructions, input) do
    [
      %{role: "system", content: instructions},
      %{role: "user", content: input}
    ]
  end

  defp generator(config) do
    Map.get(config, :generator, &ReqLLM.generate_text/3)
  end

  defp generation_options(config, opts) do
    config
    |> Map.get(:llm_options, [])
    |> Keyword.merge(Keyword.get(opts, :llm_options, []))
    |> Keyword.put(:api_key, Map.get(config, :api_key))
    |> Keyword.put(:base_url, base_url(config))
    |> Keyword.put_new(:max_tokens, max_tokens(config))
    |> maybe_put_reasoning_effort(config)
    |> maybe_put_previous_response_id(Keyword.get(opts, :previous_response_id))
  end

  defp maybe_put_previous_response_id(options, id) when is_binary(id) do
    id = String.trim(id)

    if id == "" do
      options
    else
      Keyword.update(
        options,
        :provider_options,
        [previous_response_id: id],
        fn provider_options ->
          provider_options
          |> List.wrap()
          |> Keyword.put(:previous_response_id, id)
        end
      )
    end
  end

  defp maybe_put_previous_response_id(options, _id), do: options

  defp model_spec(config) do
    config
    |> Map.get(:model)
    |> String.trim()
    |> case do
      "openai:" <> _rest = model -> model
      model -> "openai:#{model}"
    end
  end

  defp maybe_put_reasoning_effort(options, config) do
    case reasoning_effort(config) do
      nil -> options
      effort -> Keyword.put(options, :reasoning_effort, effort)
    end
  end

  defp extract_text(%ReqLLM.Response{} = response) do
    response
    |> ReqLLM.Response.text()
    |> extract_text()
  end

  defp extract_text(text) when is_binary(text) do
    text = String.trim(text)
    if text == "", do: {:error, :empty_response}, else: {:ok, text}
  end

  defp extract_text(_response), do: {:error, :missing_response_text}

  defp ensure_configured(config) do
    if configured?(config), do: :ok, else: {:error, :missing_config}
  end

  defp normalize_config(nil), do: %{}
  defp normalize_config(config), do: Enum.into(config, %{})

  defp base_url(config) do
    config
    |> Map.get(:base_url, @default_base_url)
    |> present_string_or(@default_base_url)
    |> String.trim_trailing("/")
  end

  defp max_tokens(config) do
    config
    |> Map.get(:max_tokens, @default_max_tokens)
    |> normalize_integer(@default_max_tokens)
  end

  defp reasoning_effort(config) do
    config
    |> Map.get(:reasoning_effort, @default_reasoning_effort)
    |> normalize_atom()
  end

  defp required_config_values(config) do
    config = normalize_config(config)
    [Map.get(config, :api_key), Map.get(config, :model)]
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(value), do: not is_nil(value)

  defp present_string_or(value, fallback) when is_binary(value) do
    case String.trim(value) do
      "" -> fallback
      value -> value
    end
  end

  defp present_string_or(_value, fallback), do: fallback

  defp normalize_integer(value, _fallback) when is_integer(value) and value > 0, do: value

  defp normalize_integer(value, fallback) when is_binary(value) do
    case Integer.parse(value) do
      {integer, ""} when integer > 0 -> integer
      _other -> fallback
    end
  end

  defp normalize_integer(_value, fallback), do: fallback

  defp normalize_atom(value) when is_atom(value), do: value

  defp normalize_atom(value) when is_binary(value) do
    value
    |> String.trim()
    |> case do
      "" -> nil
      "minimal" -> :minimal
      "low" -> :low
      "medium" -> :medium
      "high" -> :high
      "xhigh" -> :xhigh
      "default" -> :default
      _other -> @default_reasoning_effort
    end
  end

  defp normalize_atom(_value), do: @default_reasoning_effort
end
