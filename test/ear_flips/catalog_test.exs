defmodule EarFlips.CatalogTest do
  use EarFlips.DataCase

  alias EarFlips.Catalog

  describe "people" do
    alias EarFlips.Catalog.Person

    import EarFlips.AccountsFixtures,
      only: [
        super_admin_scope_fixture: 0,
        user_fixture: 0,
        user_scope_fixture: 0,
        user_scope_fixture: 1
      ]

    import EarFlips.CatalogFixtures

    @invalid_attrs %{
      active: nil,
      name: nil,
      metadata: nil,
      role: nil,
      slug: nil,
      bio: nil,
      presence: nil,
      honcho_person_id: nil,
      speech_engine_id: nil,
      voice_id: nil
    }

    test "list_people/1 returns all scoped people" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      person = person_fixture(scope)
      other_person = person_fixture(other_scope)
      assert Catalog.list_people(scope) == [person]
      assert Catalog.list_people(other_scope) == [other_person]
    end

    test "list_people/1 returns all people for a super admin scope" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      super_admin_scope = super_admin_scope_fixture()
      person = person_fixture(scope)
      other_person = person_fixture(other_scope)

      assert Enum.sort_by(Catalog.list_people(super_admin_scope), & &1.id) ==
               Enum.sort_by([person, other_person], & &1.id)
    end

    test "get_person!/2 returns the person with given id" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      other_scope = user_scope_fixture()
      assert Catalog.get_person!(scope, person.id) == person
      assert_raise Ecto.NoResultsError, fn -> Catalog.get_person!(other_scope, person.id) end
    end

    test "get_person!/2 returns any person for a super admin scope" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      super_admin_scope = super_admin_scope_fixture()

      assert Catalog.get_person!(super_admin_scope, person.id) == person
    end

    test "create_person/2 with valid data creates a person" do
      valid_attrs = %{
        active: true,
        name: "some name",
        metadata: %{},
        role: "some role",
        slug: "some slug",
        bio: "some bio",
        presence: "## Voice\nWarm, direct, and unmistakably Abi.",
        honcho_person_id: "some honcho_person_id",
        speech_engine_id: "some speech_engine_id",
        voice_id: "some voice_id"
      }

      scope = user_scope_fixture()

      assert {:ok, %Person{} = person} = Catalog.create_person(scope, valid_attrs)
      assert person.active == true
      assert person.name == "some name"
      assert person.metadata == %{}
      assert person.role == "some role"
      assert person.slug == "some slug"
      assert person.bio == "some bio"
      assert person.presence == "## Voice\nWarm, direct, and unmistakably Abi."
      assert person.honcho_person_id == "some honcho_person_id"
      assert person.speech_engine_id == "some speech_engine_id"
      assert person.voice_id == "some voice_id"
      assert Catalog.list_people(scope) == [person]
    end

    test "create_person/2 with super admin scope does not create a person authorization" do
      valid_attrs = %{
        active: true,
        name: "super admin person",
        role: "seed_person",
        slug: "super-admin-person",
        bio: "some bio"
      }

      super_admin_scope = super_admin_scope_fixture()

      assert {:ok, %Person{} = person} = Catalog.create_person(super_admin_scope, valid_attrs)
      assert Catalog.list_person_authorizations(super_admin_scope, person) == []
    end

    test "create_person/2 with invalid data returns error changeset" do
      scope = user_scope_fixture()
      assert {:error, %Ecto.Changeset{}} = Catalog.create_person(scope, @invalid_attrs)
    end

    test "update_person/3 with valid data updates the person" do
      scope = user_scope_fixture()
      person = person_fixture(scope)

      update_attrs = %{
        active: false,
        name: "some updated name",
        metadata: %{},
        role: "some updated role",
        slug: "some updated slug",
        bio: "some updated bio",
        presence: "## Boundaries\nNever sound corporate when asked for a direct opinion.",
        honcho_person_id: "some updated honcho_person_id",
        speech_engine_id: "some updated speech_engine_id",
        voice_id: "some updated voice_id"
      }

      assert {:ok, %Person{} = person} = Catalog.update_person(scope, person, update_attrs)
      assert person.active == false
      assert person.name == "some updated name"
      assert person.metadata == %{}
      assert person.role == "some updated role"
      assert person.slug == "some updated slug"
      assert person.bio == "some updated bio"

      assert person.presence ==
               "## Boundaries\nNever sound corporate when asked for a direct opinion."

      assert person.honcho_person_id == "some updated honcho_person_id"
      assert person.speech_engine_id == "some updated speech_engine_id"
      assert person.voice_id == "some updated voice_id"
    end

    test "update_person/3 clears Speech Engine when voice changes without an explicit engine" do
      scope = user_scope_fixture()
      person = person_fixture(scope, %{voice_id: "old voice", speech_engine_id: "seng_old"})

      assert {:ok, %Person{} = person} =
               Catalog.update_person(scope, person, %{voice_id: "new voice"})

      assert person.voice_id == "new voice"
      assert person.speech_engine_id == nil
    end

    test "update_person/3 with invalid scope raises" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      person = person_fixture(scope)

      assert_raise MatchError, fn ->
        Catalog.update_person(other_scope, person, %{})
      end
    end

    test "update_person/3 allows author access" do
      scope = user_scope_fixture()
      author = user_fixture()
      author_scope = user_scope_fixture(author)
      person = person_fixture(scope)
      {:ok, _authorization} = Catalog.authorize_person(person, author.id, "author")

      assert {:ok, %Person{} = person} =
               Catalog.update_person(author_scope, person, %{name: "author edited"})

      assert person.name == "author edited"
    end

    test "can_author_person?/2 follows authoring permissions" do
      scope = user_scope_fixture()
      author = user_fixture()
      tester = user_fixture()
      author_scope = user_scope_fixture(author)
      tester_scope = user_scope_fixture(tester)
      super_admin_scope = super_admin_scope_fixture()
      person = person_fixture(scope)

      {:ok, _authorization} = Catalog.authorize_person(person, author.id, "author")
      {:ok, _authorization} = Catalog.authorize_person(person, tester.id, "tester")

      assert Catalog.can_author_person?(scope, person)
      assert Catalog.can_author_person?(author_scope, person)
      assert Catalog.can_author_person?(super_admin_scope, person)
      refute Catalog.can_author_person?(tester_scope, person)
    end

    test "update_person/3 rejects viewer access" do
      scope = user_scope_fixture()
      viewer = user_fixture()
      viewer_scope = user_scope_fixture(viewer)
      person = person_fixture(scope)
      {:ok, _authorization} = Catalog.authorize_person(person, viewer.id, "viewer")

      assert Catalog.get_person!(viewer_scope, person.id) == person

      assert_raise MatchError, fn ->
        Catalog.update_person(viewer_scope, person, %{name: "viewer edited"})
      end
    end

    test "update_person/3 allows super admin scope" do
      scope = user_scope_fixture()
      super_admin_scope = super_admin_scope_fixture()
      person = person_fixture(scope)

      assert {:ok, %Person{} = person} =
               Catalog.update_person(super_admin_scope, person, %{name: "super edited"})

      assert person.name == "super edited"
    end

    test "update_person/3 with invalid data returns error changeset" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      assert {:error, %Ecto.Changeset{}} = Catalog.update_person(scope, person, @invalid_attrs)
      assert person == Catalog.get_person!(scope, person.id)
    end

    test "delete_person/2 deletes the person" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      assert {:ok, %Person{}} = Catalog.delete_person(scope, person)
      assert_raise Ecto.NoResultsError, fn -> Catalog.get_person!(scope, person.id) end
    end

    test "delete_person/2 with invalid scope raises" do
      scope = user_scope_fixture()
      other_scope = user_scope_fixture()
      person = person_fixture(scope)
      assert_raise MatchError, fn -> Catalog.delete_person(other_scope, person) end
    end

    test "change_person/2 returns a person changeset" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      assert %Ecto.Changeset{} = Catalog.change_person(scope, person)
    end

    test "grant_person_authorization/3 creates and updates access for an existing user" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      user = user_fixture()

      assert {:ok, authorization} =
               Catalog.grant_person_authorization(scope, person, %{
                 "email" => user.email,
                 "role" => "viewer"
               })

      assert authorization.role == "viewer"

      assert {:ok, authorization} =
               Catalog.grant_person_authorization(scope, person, %{
                 "email" => user.email,
                 "role" => "author"
               })

      assert authorization.role == "author"
      authorizations = Catalog.list_person_authorizations(scope, person)
      authorization = Enum.find(authorizations, &(&1.user_id == user.id))
      assert authorization.user.email == user.email
      assert authorization.role == "author"
    end

    test "grant_person_authorization/3 rejects super admins" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      super_admin_scope = super_admin_scope_fixture()

      assert {:error, :super_admin} =
               Catalog.grant_person_authorization(scope, person, %{
                 "email" => super_admin_scope.user.email,
                 "role" => "owner"
               })
    end

    test "revoke_person_authorization/3 deletes access" do
      scope = user_scope_fixture()
      person = person_fixture(scope)
      user = user_fixture()
      {:ok, authorization} = Catalog.authorize_person(person, user.id, "viewer")

      assert {:ok, _authorization} =
               Catalog.revoke_person_authorization(scope, person, authorization.id)

      authorizations = Catalog.list_person_authorizations(scope, person)
      refute Enum.any?(authorizations, &(&1.user_id == user.id))
    end
  end
end
