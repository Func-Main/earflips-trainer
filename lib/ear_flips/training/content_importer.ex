defmodule EarFlips.Training.ContentImporter do
  @moduledoc """
  Imports repo-owned training content files into the Training context.
  """

  alias EarFlips.Training

  def import_csv!(path, opts) when is_binary(path) and is_list(opts) do
    rows =
      path
      |> File.read!()
      |> String.trim_leading(<<0xFEFF::utf8>>)
      |> parse_csv()

    collection =
      rows
      |> csv_collection_attrs(path, opts)
      |> Training.seed_training_collection!()

    %{collection: collection, rows: length(rows)}
  end

  defp csv_collection_attrs(rows, path, opts) do
    max_position =
      rows
      |> Enum.map(&parse_position(&1["position"]))
      |> Enum.reject(&is_nil/1)
      |> Enum.max(fn -> 0 end)

    categories = categories_from_rows(rows)

    %{
      slug: Keyword.fetch!(opts, :slug),
      title: Keyword.fetch!(opts, :title),
      description: Keyword.get(opts, :description),
      active: Keyword.get(opts, :active, true),
      metadata:
        %{
          source: "csv",
          source_file: Path.basename(path)
        }
        |> Map.merge(Keyword.get(opts, :metadata, %{})),
      categories: categories,
      prompts:
        prompts_from_rows(
          rows,
          max_position,
          Keyword.get(opts, :learning_types, []),
          Keyword.get(opts, :key_overrides, %{})
        )
    }
  end

  defp categories_from_rows(rows) do
    rows
    |> Enum.reduce([], fn row, acc ->
      name = present(row["category_name"]) || "Uncategorized"
      slug = slugify(name)

      if Enum.any?(acc, &(&1.slug == slug)) do
        acc
      else
        acc ++
          [
            %{
              slug: slug,
              name: name,
              position: (length(acc) + 1) * 10,
              active: true,
              metadata: category_metadata(row)
            }
          ]
      end
    end)
  end

  defp prompts_from_rows(rows, max_position, learning_types, key_overrides) do
    rows
    |> Enum.with_index(1)
    |> Enum.reduce({[], %{}}, fn {row, row_number}, {prompts, key_counts} ->
      prompt_text = row["prompt"] |> present() |> require_value!("prompt", row_number)
      key_base = slugify(prompt_text)
      key_count = Map.get(key_counts, key_base, 0)
      key = Map.get(key_overrides, prompt_text, unique_key(key_base, key_count))

      prompt = %{
        key: key,
        category: row |> Map.get("category_name") |> present() |> category_slug(),
        prompt_text: prompt_text,
        hint_text: present(row["subtitle"]),
        voice_prompt_text: nil,
        learning_types: learning_types,
        sensitivity: "normal",
        position: parse_position(row["position"]) || max_position + row_number,
        active: true,
        metadata: prompt_metadata(row, row_number)
      }

      {[prompt | prompts], Map.put(key_counts, key_base, key_count + 1)}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp category_slug(nil), do: "uncategorized"
  defp category_slug(name), do: slugify(name)

  defp unique_key(key, 0), do: key
  defp unique_key(key, count), do: "#{key}_#{count + 1}"

  defp category_metadata(row) do
    %{}
    |> put_present("source_id", row["category_id"])
  end

  defp prompt_metadata(row, row_number) do
    %{
      "source_row" => row_number,
      "source_irl" => row["irl"] == "1"
    }
    |> put_present("source_uuid", row["uuid"])
    |> put_present("source_position", row["position"])
    |> put_present("notes", row["notes"])
    |> put_present("explicit", row["explicit"])
    |> put_present("min_people", row["min_people"])
    |> put_present("group_only", row["group_only"])
    |> put_present("category_source_id", row["category_id"])
  end

  defp put_present(metadata, key, value) do
    case present(value) do
      nil -> metadata
      value -> Map.put(metadata, key, value)
    end
  end

  defp require_value!(nil, field, row_number) do
    raise ArgumentError, "missing #{field} in CSV row #{row_number}"
  end

  defp require_value!(value, _field, _row_number), do: value

  defp parse_position(nil), do: nil
  defp parse_position(""), do: nil

  defp parse_position(value) when is_binary(value) do
    value
    |> String.trim()
    |> Integer.parse()
    |> case do
      {position, ""} -> position
      _ -> nil
    end
  end

  defp present(nil), do: nil

  defp present(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      value -> value
    end
  end

  defp slugify(value) do
    value
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]+/u, "_")
    |> String.trim("_")
    |> case do
      "" -> "item"
      slug -> slug
    end
  end

  defp parse_csv(text) do
    [headers | rows] =
      text
      |> String.split(~r/\r\n|\n|\r/, trim: true)
      |> Enum.map(&parse_csv_line/1)
      |> Enum.reject(&(&1 == [""]))

    rows
    |> Enum.map(fn row ->
      headers
      |> Enum.zip(row)
      |> Map.new()
    end)
  end

  defp parse_csv_line(line), do: parse_csv_line(String.graphemes(line), [], "", false)

  defp parse_csv_line([], fields, field, _quoted), do: Enum.reverse([field | fields])

  defp parse_csv_line([",", next | rest], fields, field, true) do
    parse_csv_line([next | rest], fields, field <> ",", true)
  end

  defp parse_csv_line([",", next | rest], fields, field, false) do
    parse_csv_line([next | rest], [field | fields], "", false)
  end

  defp parse_csv_line([","], fields, field, false) do
    Enum.reverse(["", field | fields])
  end

  defp parse_csv_line(["\"", "\"" | rest], fields, field, true) do
    parse_csv_line(rest, fields, field <> "\"", true)
  end

  defp parse_csv_line(["\"" | rest], fields, field, quoted) do
    parse_csv_line(rest, fields, field, not quoted)
  end

  defp parse_csv_line([char | rest], fields, field, quoted) do
    parse_csv_line(rest, fields, field <> char, quoted)
  end
end
