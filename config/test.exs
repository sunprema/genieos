import Config
config :genieos, Oban, testing: :manual
config :genieos, :embedding_provider, Genieos.Embeddings.TestClient
config :genieos, token_signing_secret: "FQtx5JGuwcOmzXBIj0srTUotbPV7gqiW"
config :bcrypt_elixir, log_rounds: 1
config :ash, policies: [show_policy_breakdowns?: true], disable_async?: true

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :genieos, Genieos.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "genieos_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :genieos, GenieosWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "AWeNHg1qG67aLzZ2Rx72UELHOuaCmBU0MGfOeG8c3wd3r5Ob1di5i+h+x8S9O74x",
  server: false

# In test we don't send emails
config :genieos, Genieos.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
