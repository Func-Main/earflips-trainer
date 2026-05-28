defmodule EarFlips.Catalog do
  @moduledoc """
  The Catalog context.
  """

  import Ecto.Query, warn: false
  alias Ecto.Multi
  alias EarFlips.Repo

  alias EarFlips.Accounts
  alias EarFlips.Catalog.Person
  alias EarFlips.Catalog.PersonAuthorization
  alias EarFlips.ElevenLabs
  alias EarFlips.Accounts.Scope

  @doc """
  Subscribes to scoped notifications about any person changes.

  The broadcasted messages match the pattern:

    * {:created, %Person{}}
    * {:updated, %Person{}}
    * {:deleted, %Person{}}

  """
  def subscribe_people(%Scope{} = scope) do
    key = pubsub_key(scope)

    Phoenix.PubSub.subscribe(EarFlips.PubSub, "#{key}:people")
  end

  defp broadcast_person(%Scope{} = scope, message) do
    key = pubsub_key(scope)

    Phoenix.PubSub.broadcast(EarFlips.PubSub, "#{key}:people", message)
  end

  @doc """
  Returns the list of people.

  ## Examples

      iex> list_people(scope)
      [%Person{}, ...]

  """
  def list_people(%Scope{} = scope) do
    Person
    |> authorized_people_query(scope)
    |> order_by([person: p], asc: p.name, asc: p.id)
    |> Repo.all()
  end

  @doc """
  Gets a single person.

  Raises `Ecto.NoResultsError` if the Person does not exist.

  ## Examples

      iex> get_person!(scope, 123)
      %Person{}

      iex> get_person!(scope, 456)
      ** (Ecto.NoResultsError)

  """
  def get_person!(%Scope{} = scope, id) do
    Person
    |> authorized_people_query(scope)
    |> where([person: p], p.id == ^id)
    |> Repo.one!()
  end

  def get_person_by_slug!(%Scope{} = scope, slug) when is_binary(slug) do
    Person
    |> authorized_people_query(scope)
    |> where([person: p], p.slug == ^slug)
    |> Repo.one!()
  end

  @doc """
  Creates a person.

  ## Examples

      iex> create_person(scope, %{field: value})
      {:ok, %Person{}}

      iex> create_person(scope, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_person(%Scope{} = scope, attrs) do
    multi =
      Multi.new()
      |> Multi.insert(:person, Person.changeset(%Person{}, attrs))
      |> maybe_insert_owner_authorization(scope)

    with {:ok, %{person: person}} <- Repo.transaction(multi) do
      broadcast_person(scope, {:created, person})
      {:ok, person}
    else
      {:error, _operation, changeset, _changes} -> {:error, changeset}
    end
  end

  @doc """
  Updates a person.

  ## Examples

      iex> update_person(scope, person, %{field: new_value})
      {:ok, %Person{}}

      iex> update_person(scope, person, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_person(%Scope{} = scope, %Person{} = person, attrs) do
    true = editable?(scope, person)
    attrs = maybe_clear_stale_speech_engine_id(person, attrs)

    with {:ok, person = %Person{}} <-
           person
           |> Person.changeset(attrs)
           |> Repo.update() do
      broadcast_person(scope, {:updated, person})
      {:ok, person}
    end
  end

  @doc """
  Deletes a person.

  ## Examples

      iex> delete_person(scope, person)
      {:ok, %Person{}}

      iex> delete_person(scope, person)
      {:error, %Ecto.Changeset{}}

  """
  def delete_person(%Scope{} = scope, %Person{} = person) do
    true = editable?(scope, person)

    with {:ok, person = %Person{}} <-
           Repo.delete(person) do
      broadcast_person(scope, {:deleted, person})
      {:ok, person}
    end
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking person changes.

  ## Examples

      iex> change_person(scope, person)
      %Ecto.Changeset{data: %Person{}}

  """
  def change_person(%Scope{} = scope, %Person{} = person, attrs \\ %{}) do
    true = is_nil(person.id) or editable?(scope, person)

    Person.changeset(person, attrs)
  end

  def ensure_person_speech_engine(%Scope{} = scope, %Person{} = person) do
    cond do
      present?(person.speech_engine_id) ->
        {:ok, person}

      not present?(person.voice_id) ->
        {:ok, person}

      true ->
        with {:ok, speech_engine_id} <-
               ElevenLabs.Client.create_person_speech_engine(person.name, person.voice_id),
             {:ok, person} <- set_person_speech_engine_id(scope, person, speech_engine_id) do
          {:ok, person}
        end
    end
  end

  @doc """
  Grants a user access to a person.
  """
  def authorize_person(%Person{} = person, user_id, role \\ "author") do
    %PersonAuthorization{}
    |> PersonAuthorization.changeset(%{person_id: person.id, user_id: user_id, role: role})
    |> Repo.insert()
  end

  def list_person_authorizations(%Scope{} = scope, %Person{} = person) do
    true = can_manage_person_authorizations?(scope, person)

    PersonAuthorization
    |> where([authorization], authorization.person_id == ^person.id)
    |> preload(:user)
    |> order_by([authorization], asc: authorization.role, asc: authorization.id)
    |> Repo.all()
  end

  def can_manage_person_authorizations?(%Scope{} = scope, %Person{} = person) do
    Scope.super_admin?(scope) ||
      Repo.exists?(
        from authorization in PersonAuthorization,
          where:
            authorization.user_id == ^Scope.user_id(scope) and
              authorization.person_id == ^person.id and
              authorization.role == "owner"
      )
  end

  def can_author_person?(%Scope{} = scope, %Person{} = person), do: editable?(scope, person)

  def grant_person_authorization(%Scope{} = scope, %Person{} = person, attrs) do
    true = can_manage_person_authorizations?(scope, person)

    email = attrs["email"] || attrs[:email]
    role = attrs["role"] || attrs[:role] || "viewer"

    with %Accounts.User{} = user <- Accounts.get_user_by_email(email),
         false <- user.role == "super_admin" do
      upsert_person_authorization(person, user.id, role)
    else
      nil -> {:error, :user_not_found}
      true -> {:error, :super_admin}
    end
  end

  def revoke_person_authorization(%Scope{} = scope, %Person{} = person, authorization_id) do
    true = can_manage_person_authorizations?(scope, person)

    PersonAuthorization
    |> Repo.get_by!(id: authorization_id, person_id: person.id)
    |> Repo.delete()
  end

  defp maybe_insert_owner_authorization(%Multi{} = multi, %Scope{} = scope) do
    if Scope.super_admin?(scope) do
      multi
    else
      Multi.insert(multi, :authorization, fn %{person: person} ->
        PersonAuthorization.changeset(%PersonAuthorization{}, %{
          user_id: Scope.user_id(scope),
          person_id: person.id,
          role: "owner"
        })
      end)
    end
  end

  defp upsert_person_authorization(%Person{} = person, user_id, role) do
    case Repo.get_by(PersonAuthorization, person_id: person.id, user_id: user_id) do
      nil ->
        authorize_person(person, user_id, role)

      %PersonAuthorization{} = authorization ->
        authorization
        |> PersonAuthorization.changeset(%{role: role})
        |> Repo.update()
    end
  end

  defp maybe_clear_stale_speech_engine_id(%Person{} = person, attrs) when is_map(attrs) do
    voice_id = attrs["voice_id"] || attrs[:voice_id]

    speech_engine_id_provided? =
      Map.has_key?(attrs, "speech_engine_id") || Map.has_key?(attrs, :speech_engine_id)

    if present?(voice_id) and voice_id != person.voice_id and not speech_engine_id_provided? do
      key = if Map.has_key?(attrs, :voice_id), do: :speech_engine_id, else: "speech_engine_id"
      Map.put(attrs, key, nil)
    else
      attrs
    end
  end

  defp maybe_clear_stale_speech_engine_id(_person, attrs), do: attrs

  defp set_person_speech_engine_id(%Scope{} = scope, %Person{} = person, speech_engine_id) do
    with {:ok, person = %Person{}} <-
           person
           |> Person.changeset(%{speech_engine_id: speech_engine_id})
           |> Repo.update() do
      broadcast_person(scope, {:updated, person})
      {:ok, person}
    end
  end

  defp authorized_people_query(query, %Scope{} = scope) do
    if Scope.super_admin?(scope) do
      from p in query, as: :person
    else
      from p in query,
        as: :person,
        join: authorization in PersonAuthorization,
        on: authorization.person_id == p.id,
        where: authorization.user_id == ^Scope.user_id(scope)
    end
  end

  defp editable?(%Scope{} = scope, %Person{} = person) do
    Scope.super_admin?(scope) ||
      Repo.exists?(
        from authorization in PersonAuthorization,
          where:
            authorization.user_id == ^Scope.user_id(scope) and
              authorization.person_id == ^person.id and
              authorization.role in ["owner", "author"]
      )
  end

  defp pubsub_key(%Scope{} = scope) do
    if Scope.super_admin?(scope), do: "super_admin", else: "user:#{Scope.user_id(scope)}"
  end

  defp present?(value) when is_binary(value), do: String.trim(value) != ""
  defp present?(_value), do: false
end
