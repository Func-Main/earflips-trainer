defmodule EarFlips.Repo.Migrations.CreatePeople do
  use Ecto.Migration

  def change do
    create table(:people, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string
      add :slug, :string
      add :role, :string
      add :bio, :text
      add :honcho_person_id, :string
      add :metadata, :map
      add :active, :boolean, default: true, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:people, [:slug])
    create unique_index(:people, [:honcho_person_id])
  end
end
