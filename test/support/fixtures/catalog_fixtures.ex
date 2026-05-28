defmodule EarFlips.CatalogFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `EarFlips.Catalog` context.
  """

  @doc """
  Generate a person.
  """
  def person_fixture(scope, attrs \\ %{}) do
    unique_slug = "person-#{System.unique_integer([:positive])}"
    unique_honcho_person_id = "honcho-person-#{System.unique_integer([:positive])}"

    attrs =
      Enum.into(attrs, %{
        active: true,
        bio: "some bio",
        honcho_person_id: unique_honcho_person_id,
        metadata: %{},
        name: "some name",
        role: "some role",
        slug: unique_slug,
        speech_engine_id: "seng_#{System.unique_integer([:positive])}",
        voice_id: "voice-#{System.unique_integer([:positive])}"
      })

    {:ok, person} = EarFlips.Catalog.create_person(scope, attrs)
    person
  end
end
