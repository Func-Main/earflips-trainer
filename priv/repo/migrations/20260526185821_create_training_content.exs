defmodule EarFlips.Repo.Migrations.CreateTrainingContent do
  use Ecto.Migration

  def change do
    create table(:training_collections, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :slug, :string, null: false
      add :title, :string, null: false
      add :description, :text
      add :metadata, :map, null: false, default: %{}
      add :active, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create unique_index(:training_collections, [:slug])
    create index(:training_collections, [:active])

    create table(:training_categories, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :training_collection_id,
          references(:training_collections, type: :binary_id, on_delete: :delete_all),
          null: false

      add :slug, :string, null: false
      add :name, :string, null: false
      add :position, :integer, null: false, default: 0
      add :metadata, :map, null: false, default: %{}
      add :active, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create index(:training_categories, [:training_collection_id])
    create index(:training_categories, [:active])
    create unique_index(:training_categories, [:training_collection_id, :slug])

    create table(:training_prompts, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :training_collection_id,
          references(:training_collections, type: :binary_id, on_delete: :delete_all),
          null: false

      add :training_category_id,
          references(:training_categories, type: :binary_id, on_delete: :nilify_all)

      add :key, :string, null: false
      add :category, :string, null: false
      add :prompt_text, :text, null: false
      add :hint_text, :text
      add :voice_prompt_text, :text
      add :learning_types, {:array, :string}, null: false, default: []
      add :sensitivity, :string, null: false, default: "normal"
      add :position, :integer, null: false
      add :metadata, :map, null: false, default: %{}
      add :active, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create index(:training_prompts, [:training_collection_id])
    create index(:training_prompts, [:training_category_id])
    create index(:training_prompts, [:active])
    create unique_index(:training_prompts, [:training_collection_id, :key])
  end
end
