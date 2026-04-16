defmodule GenieosWeb.ApprovalBarHooks do
  @moduledoc """
  LiveView on_mount hook that subscribes to approval PubSub and populates
  `pending_approvals_count` in the socket assigns, making it available to
  the app.html.heex layout on every page.
  """

  import Phoenix.LiveView
  import Phoenix.Component

  def on_mount(:default, _params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "approvals:new")
    end

    count = Genieos.MCP.count_pending_approvals()
    {:cont, assign(socket, :pending_approvals_count, count)}
  end
end
