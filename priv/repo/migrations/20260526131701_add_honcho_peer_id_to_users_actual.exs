defmodule EarFlips.Repo.Migrations.AddHonchoPeerIdToUsersActual do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :honcho_peer_id, :string
    end

    create unique_index(:users, [:honcho_peer_id])
  end
end
