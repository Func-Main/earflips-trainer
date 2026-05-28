defmodule EarFlipsWeb.AdminLive.Formatting do
  @moduledoc false

  def datetime(nil), do: "Not recorded"

  def datetime(%DateTime{} = datetime) do
    datetime
    |> DateTime.truncate(:second)
    |> Calendar.strftime("%Y-%m-%d %H:%M:%S UTC")
  end

  def compact_id(nil), do: "None"

  def compact_id(value) when is_binary(value) do
    if String.length(value) > 18 do
      String.slice(value, 0, 18) <> "..."
    else
      value
    end
  end

  def compact_id(value), do: to_string(value)

  def map_size_label(value) when is_map(value), do: "#{map_size(value)} keys"
  def map_size_label(_value), do: "No data"
end
