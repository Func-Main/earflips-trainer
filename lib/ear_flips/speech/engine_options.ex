defmodule EarFlips.Speech.EngineOptions do
  @moduledoc """
  Small allowlist for per-session LLM settings used by voice tests.
  """

  alias EarFlips.OpenAI
  alias EarFlips.Voice.VoiceSession

  @models [
    {"gpt-5-nano", "GPT-5 nano"},
    {"gpt-5-mini", "GPT-5 mini"},
    {"gpt-5", "GPT-5"}
  ]

  @reasoning_efforts [
    {"minimal", "Minimal"},
    {"low", "Low"},
    {"medium", "Medium"},
    {"high", "High"}
  ]

  @default_max_tokens 320
  @minimum_default_max_tokens 320

  def models, do: @models
  def reasoning_efforts, do: @reasoning_efforts

  def defaults do
    config = OpenAI.Client.config()

    %{
      "model" => valid_model(Map.get(config, :model)),
      "reasoning_effort" => valid_reasoning_effort(Map.get(config, :reasoning_effort)),
      "max_tokens" => valid_max_tokens(Map.get(config, :max_tokens))
    }
  end

  def from_params(params) do
    defaults = defaults()

    model = Map.get(params, "openai_model", defaults["model"])
    reasoning_effort = Map.get(params, "openai_reasoning_effort", defaults["reasoning_effort"])
    max_tokens = Map.get(params, "openai_max_tokens", defaults["max_tokens"])

    with {:ok, model} <- validate_model(model),
         {:ok, reasoning_effort} <- validate_reasoning_effort(reasoning_effort),
         {:ok, max_tokens} <- validate_max_tokens(max_tokens) do
      {:ok,
       %{
         "openai" => %{
           "model" => model,
           "reasoning_effort" => reasoning_effort,
           "max_tokens" => max_tokens
         }
       }}
    end
  end

  def openai_config_overrides(%VoiceSession{metadata: metadata}) when is_map(metadata) do
    metadata
    |> Map.get("openai", %{})
    |> case do
      openai when is_map(openai) ->
        openai
        |> maybe_put_model(%{})
        |> maybe_put_reasoning_effort(openai)
        |> maybe_put_max_tokens(openai)

      _other ->
        %{}
    end
  end

  def openai_config_overrides(_voice_session), do: %{}

  defp maybe_put_model(openai, overrides) do
    case validate_model(Map.get(openai, "model")) do
      {:ok, model} -> Map.put(overrides, :model, model)
      {:error, _reason} -> overrides
    end
  end

  defp maybe_put_reasoning_effort(overrides, openai) do
    case validate_reasoning_effort(Map.get(openai, "reasoning_effort")) do
      {:ok, reasoning_effort} -> Map.put(overrides, :reasoning_effort, reasoning_effort)
      {:error, _reason} -> overrides
    end
  end

  defp maybe_put_max_tokens(overrides, openai) do
    case validate_max_tokens(Map.get(openai, "max_tokens")) do
      {:ok, max_tokens} -> Map.put(overrides, :max_tokens, max_tokens)
      {:error, _reason} -> overrides
    end
  end

  defp valid_model(model) do
    case validate_model(model) do
      {:ok, model} -> model
      {:error, _reason} -> "gpt-5-nano"
    end
  end

  defp valid_reasoning_effort(reasoning_effort) do
    case validate_reasoning_effort(reasoning_effort) do
      {:ok, reasoning_effort} -> reasoning_effort
      {:error, _reason} -> "minimal"
    end
  end

  defp valid_max_tokens(max_tokens) do
    case validate_max_tokens(max_tokens) do
      {:ok, max_tokens} -> max(max_tokens, @minimum_default_max_tokens)
      {:error, _reason} -> @default_max_tokens
    end
  end

  defp validate_model(model) when is_binary(model) do
    model = String.trim(model)

    if model in model_ids() do
      {:ok, model}
    else
      {:error, :invalid_model}
    end
  end

  defp validate_model(_model), do: {:error, :invalid_model}

  defp validate_reasoning_effort(reasoning_effort) when is_binary(reasoning_effort) do
    reasoning_effort = String.trim(reasoning_effort)

    if reasoning_effort in reasoning_effort_ids() do
      {:ok, reasoning_effort}
    else
      {:error, :invalid_reasoning_effort}
    end
  end

  defp validate_reasoning_effort(reasoning_effort) when is_atom(reasoning_effort) do
    reasoning_effort
    |> Atom.to_string()
    |> validate_reasoning_effort()
  end

  defp validate_reasoning_effort(_reasoning_effort), do: {:error, :invalid_reasoning_effort}

  defp validate_max_tokens(max_tokens) when is_integer(max_tokens) and max_tokens in 40..1000 do
    {:ok, max_tokens}
  end

  defp validate_max_tokens(max_tokens) when is_binary(max_tokens) do
    case Integer.parse(String.trim(max_tokens)) do
      {max_tokens, ""} -> validate_max_tokens(max_tokens)
      _other -> {:error, :invalid_max_tokens}
    end
  end

  defp validate_max_tokens(_max_tokens), do: {:error, :invalid_max_tokens}

  defp model_ids, do: Enum.map(@models, &elem(&1, 0))
  defp reasoning_effort_ids, do: Enum.map(@reasoning_efforts, &elem(&1, 0))
end
