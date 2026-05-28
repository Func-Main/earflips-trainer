defmodule EarFlips.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      EarFlipsWeb.Telemetry,
      EarFlips.Repo,
      {DNSCluster, query: Application.get_env(:ear_flips, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: EarFlips.PubSub},
      {Task.Supervisor, name: EarFlips.Honcho.MemoryTaskSupervisor},
      # Start a worker by calling: EarFlips.Worker.start_link(arg)
      # {EarFlips.Worker, arg},
      # Start to serve requests, typically the last entry
      EarFlipsWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: EarFlips.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    EarFlipsWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
