defmodule EarFlips.Training.TrainingPrompt do
  use Ecto.Schema
  import Ecto.Changeset

  alias EarFlips.Training.TrainingCategory
  alias EarFlips.Training.TrainingCollection

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "training_prompts" do
    field :key, :string
    field :category, :string
    field :prompt_text, :string
    field :hint_text, :string
    field :voice_prompt_text, :string
    field :learning_types, {:array, :string}, default: []
    field :sensitivity, :string, default: "normal"
    field :position, :integer
    field :metadata, :map, default: %{}
    field :active, :boolean, default: true

    belongs_to :training_collection, TrainingCollection
    belongs_to :training_category, TrainingCategory

    timestamps(type: :utc_datetime)
  end

  @sensitivities ~w(normal sensitive)

  @doc false
  def changeset(prompt, attrs) do
    prompt
    |> cast(attrs, [
      :training_collection_id,
      :training_category_id,
      :key,
      :category,
      :prompt_text,
      :hint_text,
      :voice_prompt_text,
      :learning_types,
      :sensitivity,
      :position,
      :metadata,
      :active
    ])
    |> validate_required([
      :training_collection_id,
      :key,
      :category,
      :prompt_text,
      :learning_types,
      :sensitivity,
      :position,
      :active
    ])
    |> validate_inclusion(:sensitivity, @sensitivities)
    |> foreign_key_constraint(:training_collection_id)
    |> foreign_key_constraint(:training_category_id)
    |> unique_constraint([:training_collection_id, :key])
  end
end
