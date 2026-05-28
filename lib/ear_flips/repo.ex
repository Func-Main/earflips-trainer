defmodule EarFlips.Repo do
  use Ecto.Repo,
    otp_app: :ear_flips,
    adapter: Ecto.Adapters.Postgres
end
