defmodule EarFlips.Speech.EngineOptionsTest do
  use ExUnit.Case, async: false

  alias EarFlips.Speech.EngineOptions

  setup do
    original_config = Application.get_env(:ear_flips, EarFlips.OpenAI)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.OpenAI, original_config)
    end)
  end

  test "defaults use a voice-safe output token limit" do
    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      max_tokens: nil
    )

    assert EngineOptions.defaults()["max_tokens"] == 320
  end

  test "defaults raise legacy low configured token limits to the voice-safe floor" do
    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      max_tokens: "120"
    )

    assert EngineOptions.defaults()["max_tokens"] == 320
  end

  test "from_params allows longer spoken replies" do
    assert {:ok,
            %{
              "openai" => %{
                "model" => "gpt-5-nano",
                "reasoning_effort" => "minimal",
                "max_tokens" => 800
              }
            }} =
             EngineOptions.from_params(%{
               "openai_model" => "gpt-5-nano",
               "openai_reasoning_effort" => "minimal",
               "openai_max_tokens" => "800"
             })
  end
end
