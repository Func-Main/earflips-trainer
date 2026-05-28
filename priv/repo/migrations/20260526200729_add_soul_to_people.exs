defmodule EarFlips.Repo.Migrations.AddSoulToPeople do
  use Ecto.Migration

  def change do
    alter table(:people) do
      add :soul, :text
    end
  end
end
