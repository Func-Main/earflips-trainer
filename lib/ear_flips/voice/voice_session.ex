defmodule EarFlips.Voice.VoiceSession do
  use Ecto.Schema
  import Ecto.Changeset

  alias EarFlips.Accounts.User
  alias EarFlips.Catalog.Person

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "voice_sessions" do
    field :conversation_id, :string
    field :mode, :string
    field :status, :string, default: "pending"
    field :honcho_session_id, :string
    field :transcript, :map, default: %{}
    field :metadata, :map, default: %{}
    field :started_at, :utc_datetime_usec
    field :ended_at, :utc_datetime_usec

    belongs_to :user, User
    belongs_to :person, Person

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(voice_session, attrs) do
    voice_session
    |> cast(attrs, [
      :user_id,
      :person_id,
      :conversation_id,
      :mode,
      :status,
      :honcho_session_id,
      :transcript,
      :metadata,
      :started_at,
      :ended_at
    ])
    |> validate_required([:user_id, :person_id, :mode, :status, :started_at])
    |> validate_inclusion(:mode, ["author", "test", "guided_training"])
    |> validate_inclusion(:status, ["pending", "active", "ended", "failed"])
    |> unique_constraint(:conversation_id)
  end
end
