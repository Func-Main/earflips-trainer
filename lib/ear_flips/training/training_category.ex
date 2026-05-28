defmodule EarFlips.Training.TrainingCategory do
  use Ecto.Schema
  import Ecto.Changeset

  alias EarFlips.Training.TrainingCollection
  alias EarFlips.Training.TrainingPrompt

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "training_categories" do
    field :slug, :string
    field :name, :string
    field :position, :integer, default: 0
    field :metadata, :map, default: %{}
    field :active, :boolean, default: true

    belongs_to :training_collection, TrainingCollection
    has_many :prompts, TrainingPrompt

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(category, attrs) do
    category
    |> cast(attrs, [
      :training_collection_id,
      :slug,
      :name,
      :position,
      :metadata,
      :active
    ])
    |> validate_required([:training_collection_id, :slug, :name, :position, :active])
    |> foreign_key_constraint(:training_collection_id)
    |> unique_constraint([:training_collection_id, :slug])
  end
end
