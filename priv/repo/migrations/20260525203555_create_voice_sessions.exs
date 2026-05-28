defmodule EarFlips.Repo.Migrations.CreateVoiceSessions do
  use Ecto.Migration

  def change do
    create table(:voice_sessions, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :conversation_id, :string
      add :mode, :string, null: false
      add :status, :string, null: false, default: "pending"
      add :honcho_session_id, :string
      add :transcript, :map
      add :metadata, :map
      add :started_at, :utc_datetime_usec
      add :ended_at, :utc_datetime_usec
      add :user_id, references(:users, type: :binary_id, on_delete: :nothing), null: false
      add :person_id, references(:people, type: :binary_id, on_delete: :nothing), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:voice_sessions, [:user_id])
    create index(:voice_sessions, [:person_id])
    create unique_index(:voice_sessions, [:conversation_id])
  end
end
