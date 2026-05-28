defmodule EarFlips.Catalog.PersonAuthorization do
  use Ecto.Schema
  import Ecto.Changeset

  alias EarFlips.Accounts.User
  alias EarFlips.Catalog.Person

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "person_authorizations" do
    field :role, :string, default: "author"

    belongs_to :user, User
    belongs_to :person, Person

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(person_authorization, attrs) do
    person_authorization
    |> cast(attrs, [:user_id, :person_id, :role])
    |> validate_required([:user_id, :person_id, :role])
    |> validate_inclusion(:role, ["owner", "author", "tester", "viewer"])
    |> unique_constraint([:user_id, :person_id])
  end
end
