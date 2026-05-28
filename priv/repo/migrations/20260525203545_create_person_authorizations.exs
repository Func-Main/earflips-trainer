defmodule EarFlips.Repo.Migrations.CreatePersonAuthorizations do
  use Ecto.Migration

  def change do
    create table(:person_authorizations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :person_id, references(:people, type: :binary_id, on_delete: :delete_all), null: false
      add :role, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:person_authorizations, [:user_id])
    create index(:person_authorizations, [:person_id])
    create unique_index(:person_authorizations, [:user_id, :person_id])
  end
end
