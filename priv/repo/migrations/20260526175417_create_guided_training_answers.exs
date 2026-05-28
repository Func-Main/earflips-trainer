defmodule EarFlips.Repo.Migrations.CreateGuidedTrainingAnswers do
  use Ecto.Migration

  def change do
    create table(:guided_training_answers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :pack_slug, :string, null: false
      add :card_id, :string, null: false
      add :prompt_text, :text, null: false
      add :transcript, :text, null: false
      add :status, :string, null: false
      add :revision, :integer, null: false

      add :supersedes_id,
          references(:guided_training_answers, type: :binary_id, on_delete: :nilify_all)

      add :honcho_session_id, :string
      add :honcho_message_id, :string
      add :metadata, :map, null: false, default: %{}
      add :creator_user_id, references(:users, type: :binary_id, on_delete: :nothing), null: false
      add :person_id, references(:people, type: :binary_id, on_delete: :nothing), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:guided_training_answers, [:person_id])
    create index(:guided_training_answers, [:creator_user_id])
    create index(:guided_training_answers, [:supersedes_id])

    create index(:guided_training_answers, [
             :person_id,
             :creator_user_id,
             :pack_slug,
             :card_id,
             :revision
           ])
  end
end
