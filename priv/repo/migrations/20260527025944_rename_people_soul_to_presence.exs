defmodule EarFlips.Repo.Migrations.RenamePeopleSoulToPresence do
  use Ecto.Migration

  def change do
    rename table(:people), :soul, to: :presence
  end
end
