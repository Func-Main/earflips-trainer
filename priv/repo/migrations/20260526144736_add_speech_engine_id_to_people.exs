defmodule EarFlips.Repo.Migrations.AddSpeechEngineIdToPeople do
  use Ecto.Migration

  def change do
    alter table(:people) do
      add :speech_engine_id, :string
    end

    create index(:people, [:speech_engine_id])
  end
end
