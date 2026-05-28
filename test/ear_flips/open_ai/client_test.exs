defmodule EarFlips.OpenAI.ClientTest do
  use ExUnit.Case, async: false

  alias EarFlips.OpenAI.Client

  setup do
    original_config = Application.get_env(:ear_flips, EarFlips.OpenAI)

    on_exit(fn ->
      Application.put_env(:ear_flips, EarFlips.OpenAI, original_config)
    end)
  end

  test "generate_text/3 delegates to ReqLLM with OpenAI options and extracts text" do
    generator = fn model, messages, opts ->
      assert model == "openai:gpt-5-nano"

      assert messages == [
               %{role: "system", content: "Be brief."},
               %{role: "user", content: "Say hello."}
             ]

      assert opts[:api_key] == "openai-key"
      assert opts[:base_url] == "https://api.openai.test/v1"
      assert opts[:max_tokens] == 80
      assert opts[:reasoning_effort] == :low
      refute Keyword.has_key?(opts, :provider_options)

      {:ok, "Hello."}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      base_url: "https://api.openai.test/v1",
      reasoning_effort: "low",
      max_tokens: "80",
      generator: generator
    )

    assert {:ok, "Hello."} = Client.generate_text("Be brief.", "Say hello.")
  end

  test "generate_response/3 passes previous_response_id through provider options" do
    generator = fn _model, _messages, opts ->
      assert opts[:provider_options][:previous_response_id] == "resp_previous"

      {:ok, response("Hello again.", "resp_next")}
    end

    Application.put_env(:ear_flips, EarFlips.OpenAI,
      api_key: "openai-key",
      model: "gpt-5-nano",
      generator: generator
    )

    assert {:ok, llm_response} =
             Client.generate_response("Be brief.", "Say hello again.",
               previous_response_id: "resp_previous"
             )

    assert Client.response_text(llm_response) == {:ok, "Hello again."}
    assert Client.response_id(llm_response) == "resp_next"
  end

  test "generate_text/3 reports missing config" do
    Application.put_env(:ear_flips, EarFlips.OpenAI, api_key: nil, model: nil)

    assert {:error, :missing_config} = Client.generate_text("Be brief.", "Say hello.")
  end

  defp response(text, id) do
    %ReqLLM.Response{
      id: id,
      model: "gpt-5-nano",
      context: ReqLLM.Context.new(),
      message: ReqLLM.Context.assistant(text)
    }
  end
end
