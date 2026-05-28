defmodule EarFlips.Repo.Migrations.AddVoiceIdToPeople do
  use Ecto.Migration

  def change do
    alter table(:people) do
      add :voice_id, :string
    end

    execute "UPDATE people SET voice_id = 'PIGsltMj3gFMR34aFDI3' WHERE slug = 'abi' AND voice_id IS NULL",
            "UPDATE people SET voice_id = NULL WHERE slug = 'abi' AND voice_id = 'PIGsltMj3gFMR34aFDI3'"
  end
end
