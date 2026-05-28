defmodule EarFlips.Training.TrainingCollection do
  use Ecto.Schema
  import Ecto.Changeset

  alias EarFlips.Training.TrainingCategory
  alias EarFlips.Training.TrainingPrompt

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "training_collections" do
    field :slug, :string
    field :title, :string
    field :description, :string
    field :metadata, :map, default: %{}
    field :active, :boolean, default: true

    has_many :categories, TrainingCategory
    has_many :prompts, TrainingPrompt

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(collection, attrs) do
    collection
    |> cast(attrs, [:slug, :title, :description, :metadata, :active])
    |> validate_required([:slug, :title, :active])
    |> unique_constraint(:slug)
  end
end
