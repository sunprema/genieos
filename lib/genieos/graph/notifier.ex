defmodule Genieos.Graph.Notifier do
  @moduledoc """
  Keeps the in-memory Rust graph in sync with the `graph_edges` table.

  Fires after every Ash action on `Genieos.Graph.Edge`. The three cases map
  directly to the three NIF mutation functions.
  """

  use Ash.Notifier

  def notify(%Ash.Notifier.Notification{
        resource: Genieos.Graph.Edge,
        action: %{type: :create},
        data: edge
      }) do
    Genieos.Graph.add_edge(edge)
    :ok
  end

  def notify(%Ash.Notifier.Notification{
        resource: Genieos.Graph.Edge,
        action: %{type: :update},
        data: edge
      }) do
    Genieos.Graph.update_edge_enforcement(edge.id, edge.enforcement_active)
    :ok
  end

  def notify(%Ash.Notifier.Notification{
        resource: Genieos.Graph.Edge,
        action: %{type: :destroy},
        data: edge
      }) do
    Genieos.Graph.remove_edge(edge.id)
    :ok
  end

  def notify(_), do: :ok
end
