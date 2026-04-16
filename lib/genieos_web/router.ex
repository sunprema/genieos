defmodule GenieosWeb.Router do
  use GenieosWeb, :router

  import Oban.Web.Router
  use AshAuthentication.Phoenix.Router

  import AshAuthentication.Plug.Helpers

  pipeline :graphql do
    plug :load_from_bearer
    plug :set_actor, :user
    plug AshGraphql.Plug
  end

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {GenieosWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :load_from_session
  end

  pipeline :api do
    plug :accepts, ["json"]
    plug :load_from_bearer
    plug :set_actor, :user
  end

  pipeline :mcp do
    plug :accepts, ["json"]
    plug Genieos.MCP.AuthPlug
  end

  scope "/", GenieosWeb do
    pipe_through :browser

    ash_authentication_live_session :authenticated_routes,
      layout: {GenieosWeb.Layouts, :app},
      on_mount: [GenieosWeb.ApprovalBarHooks] do
      live "/", OverviewLive, :index

      live "/decisions", DecisionsLive.Index, :index
      live "/decisions/new", DecisionsLive.New, :new
      live "/decisions/:id", DecisionsLive.Show, :show
      live "/decisions/:id/edit", DecisionsLive.Edit, :edit

      live "/skills", SkillsLive.Index, :index
      live "/skills/new", SkillsLive.New, :new
      live "/skills/:id", SkillsLive.Show, :show

      live "/agents", AgentsLive.Index, :index

      live "/audit", AuditLive.Index, :index

      live "/settings", SettingsLive, :index

      live "/approvals", ApprovalsLive, :index
    end
  end

  scope "/gql" do
    pipe_through [:graphql]

    forward "/playground", Absinthe.Plug.GraphiQL,
      schema: Module.concat(["GenieosWeb.GraphqlSchema"]),
      socket: Module.concat(["GenieosWeb.GraphqlSocket"]),
      interface: :simple

    forward "/", Absinthe.Plug, schema: Module.concat(["GenieosWeb.GraphqlSchema"])
  end

  scope "/", GenieosWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/home", PageController, :home
    auth_routes AuthController, Genieos.Accounts.User, path: "/auth"
    sign_out_route AuthController

    # Remove these if you'd like to use your own authentication views
    sign_in_route register_path: "/register",
                  reset_path: "/reset",
                  auth_routes_prefix: "/auth",
                  on_mount: [{GenieosWeb.LiveUserAuth, :live_no_user}],
                  overrides: [
                    GenieosWeb.AuthOverrides,
                    Elixir.AshAuthentication.Phoenix.Overrides.DaisyUI
                  ]

    # Remove this if you do not want to use the reset password feature
    reset_route auth_routes_prefix: "/auth",
                overrides: [
                  GenieosWeb.AuthOverrides,
                  Elixir.AshAuthentication.Phoenix.Overrides.DaisyUI
                ]

    # Remove this if you do not use the confirmation strategy
    confirm_route Genieos.Accounts.User, :confirm_new_user,
      auth_routes_prefix: "/auth",
      overrides: [GenieosWeb.AuthOverrides, Elixir.AshAuthentication.Phoenix.Overrides.DaisyUI]

    # Remove this if you do not use the magic link strategy.
    magic_sign_in_route(Genieos.Accounts.User, :magic_link,
      auth_routes_prefix: "/auth",
      overrides: [GenieosWeb.AuthOverrides, Elixir.AshAuthentication.Phoenix.Overrides.DaisyUI]
    )
  end

  scope "/mcp", GenieosWeb do
    pipe_through :mcp

    post "/", MCPController, :handle
  end

  # Other scopes may use custom stacks.
  # scope "/api", GenieosWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:genieos, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: GenieosWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end

    scope "/" do
      pipe_through :browser

      oban_dashboard("/oban")
    end
  end

  if Application.compile_env(:genieos, :dev_routes) do
    import AshAdmin.Router

    scope "/admin" do
      pipe_through :browser

      ash_admin "/"
    end
  end
end
