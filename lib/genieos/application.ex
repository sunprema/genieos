defmodule Genieos.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    Genieos.Telemetry.attach()

    # ETS table for MCP rate limiting — persists for the lifetime of the VM
    :ets.new(:mcp_rate_limit, [:named_table, :public, :set, read_concurrency: true])

    children = [
      GenieosWeb.Telemetry,
      Genieos.Repo,
      {DNSCluster, query: Application.get_env(:genieos, :dns_cluster_query) || :ignore},
      {Oban,
       AshOban.config(
         Application.fetch_env!(:genieos, :ash_domains),
         Application.fetch_env!(:genieos, Oban)
       )},
      {Phoenix.PubSub, name: Genieos.PubSub},
      Genieos.Graph.Supervisor,
      # Start to serve requests, typically the last entry
      GenieosWeb.Endpoint,
      {Absinthe.Subscription, GenieosWeb.Endpoint},
      AshGraphql.Subscription.Batcher,
      {AshAuthentication.Supervisor, [otp_app: :genieos]}
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Genieos.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    GenieosWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
