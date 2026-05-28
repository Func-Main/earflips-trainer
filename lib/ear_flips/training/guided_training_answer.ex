defmodule EarFlips.Training.GuidedTrainingAnswer do
  use Ecto.Schema
  import Ecto.Changeset

  alias EarFlips.Accounts.User
  alias EarFlips.Catalog.Person

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "guided_training_answers" do
    field :pack_slug, :string
    field :card_id, :string
    field :prompt_text, :string
    field :transcript, :string
    field :status, :string
    field :revision, :integer
    field :honcho_session_id, :string
    field :honcho_message_id, :string
    field :metadata, :map, default: %{}

    belongs_to :person, Person
    belongs_to :creator_user, User
    belongs_to :supersedes, __MODULE__

    timestamps(type: :utc_datetime)
  end

  @statuses ~w(applied pending failed skipped)

  @doc false
  def changeset(answer, attrs) do
    answer
    |> cast(attrs, [
      :person_id,
      :creator_user_id,
      :pack_slug,
      :card_id,
      :prompt_text,
      :transcript,
      :status,
      :revision,
      :supersedes_id,
      :honcho_session_id,
      :honcho_message_id,
      :metadata
    ])
    |> validate_required([
      :person_id,
      :creator_user_id,
      :pack_slug,
      :card_id,
      :prompt_text,
      :transcript,
      :status,
      :revision
    ])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:revision, greater_than: 0)
  end
end
