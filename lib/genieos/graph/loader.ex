defmodule Genieos.Graph.Loader do
  @moduledoc """
  Supervised startup task that populates the in-memory Rust graph from the DB.

  Runs once when the application starts. If it crashes (e.g. DB unavailable at
  boot), `Genieos.Graph.Supervisor` restarts it and the graph is re-populated
  from scratch — the NIF clear() call at the top of `load/0` makes this safe.

  Rule 4.3 exception: `authorize?: false` is intentional here — no user context
  is available during startup.
  """

  require Logger

  def load do
    Logger.info("[Graph.Loader] Populating in-memory graph from database")

    # Mark not-ready at start of (re)load
    :persistent_term.put({:genieos, :graph_ready}, false)

    # Wipe first so a restart doesn't double-insert edges.
    Genieos.Graph.Native.reset_graph()

    adrs = Genieos.Decisions.list_adrs!(authorize?: false)

    Enum.each(adrs, fn adr ->
      Genieos.Graph.add_node(adr.id, "decision", adr.title)
    end)

    skills = Genieos.Skills.list_skills!(authorize?: false)

    Enum.each(skills, fn skill ->
      Genieos.Graph.add_node(skill.id, "skill", skill.name)
    end)

    edges = Genieos.Graph.list_edges!(authorize?: false)

    Enum.each(edges, fn edge ->
      Genieos.Graph.add_edge(edge)
    end)

    Logger.info(
      "[Graph.Loader] Loaded #{Genieos.Graph.node_count()} nodes, " <>
        "#{Genieos.Graph.edge_count()} edges"
    )

    :persistent_term.put({:genieos, :graph_ready}, true)
  end

  def start_link(_opts) do
    Task.start_link(fn -> load() end)
  end

  def child_spec(opts) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :worker,
      restart: :transient
    }
  end
end
