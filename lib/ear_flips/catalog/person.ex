defmodule EarFlips.Catalog.Person do
  use Ecto.Schema
  import Ecto.Changeset

  alias EarFlips.Catalog.PersonAuthorization

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "people" do
    field :name, :string
    field :slug, :string
    field :role, :string
    field :bio, :string
    field :presence, :string
    field :honcho_person_id, :string
    field :voice_id, :string
    field :speech_engine_id, :string
    field :metadata, :map, default: %{}
    field :active, :boolean, default: true

    has_many :person_authorizations, PersonAuthorization

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(person, attrs) do
    person
    |> cast(attrs, [
      :name,
      :slug,
      :role,
      :bio,
      :presence,
      :honcho_person_id,
      :voice_id,
      :speech_engine_id,
      :metadata,
      :active
    ])
    |> validate_required([:name, :slug, :role, :active])
    |> unique_constraint(:slug)
  end
end
