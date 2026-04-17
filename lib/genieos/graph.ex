defmodule Genieos.Graph do
  @moduledoc """
  The governance graph — Ash domain for `GraphEdge` records and NIF wrapper
  for the in-memory Rust graph engine.

  All database mutations go through Ash (create_edge, update_edge, destroy_edge),
  which triggers `Genieos.Graph.Notifier` to keep the NIF in sync.

  All hot-path reads (get_edges_for_skill, get_outbound_edges_for_decision) hit
  the NIF directly — no DB round-trip.

  Per rule 6.2 in CLAUDE.md, every NIF call is wrapped in try/rescue with
  fail-open semantics: log the error, return a safe default, never crash the
  calling process.
  """

  use Ash.Domain, otp_app: :genieos

  alias Genieos.Graph.Native

  require Ash.Query
  require Logger

  resources do
    resource Genieos.Graph.Edge do
      define :create_edge, action: :create
      define :update_edge, action: :update
      define :destroy_edge, action: :destroy
      define :list_edges, action: :read
      define :get_edge, action: :read, get_by: [:id]
    end
  end

  # ── NIF wrapper functions ─────────────────────────────────────────────────

  def ping do
    try do
      Native.ping()
    rescue
      e ->
        Logger.error("[Graph] NIF ping failed: #{Exception.message(e)}")
        {:error, :nif_error}
    end
  end

  def add_node(id, node_type, label) do
    try do
      Native.add_node(id, to_string(node_type), label || "")
    rescue
      e ->
        Logger.error("[Graph] add_node failed: #{Exception.message(e)}, id=#{id}")
        :ok
    end
  end

  def remove_node(id) do
    try do
      Native.remove_node(id)
    rescue
      e ->
        Logger.error("[Graph] remove_node failed: #{Exception.message(e)}, id=#{id}")
        :ok
    end
  end

  @doc """
  Inserts an edge into the NIF graph. Called by `Genieos.Graph.Notifier` after
  a `GraphEdge` record is created in the DB, and by `Genieos.Graph.Loader` on
  startup.
  """
  def add_edge(%Genieos.Graph.Edge{} = edge) do
    try do
      Native.add_edge(encode_edge(edge))
    rescue
      e ->
        Logger.error("[Graph] add_edge failed: #{Exception.message(e)}, edge_id=#{edge.id}")
        :ok
    end
  end

  def remove_edge(edge_id) do
    try do
      Native.remove_edge(edge_id)
    rescue
      e ->
        Logger.error("[Graph] remove_edge failed: #{Exception.message(e)}, edge_id=#{edge_id}")
        :ok
    end
  end

  def update_edge_enforcement(edge_id, active) do
    try do
      Native.update_edge_enforcement(edge_id, active)
    rescue
      e ->
        Logger.error("[Graph] update_edge_enforcement failed: #{Exception.message(e)}")
        :ok
    end
  end

  @doc """
  Returns active governance edges for a skill. Called on every MCP execute_skill.
  Returns `{:ok, edges}` on success, `{:ok, []}` on NIF error (fail-open).
  """
  def get_edges_for_skill(skill_id) do
    start = System.monotonic_time(:microsecond)

    result =
      try do
        {:ok, Native.get_edges_for_skill(skill_id) |> Enum.map(&decode_edge/1)}
      rescue
        e ->
          Logger.error(
            "[Graph] get_edges_for_skill failed: #{Exception.message(e)}, skill_id=#{skill_id}"
          )

          {:ok, []}
      end

    duration_us = System.monotonic_time(:microsecond) - start
    edge_count = result |> elem(1) |> length()

    :telemetry.execute(
      [:genieos, :graph, :traversal, :stop],
      %{duration_us: duration_us, edge_count: edge_count},
      %{skill_id: skill_id}
    )

    result
  end

  def get_all_edges_for_skill(skill_id) do
    try do
      {:ok, Native.get_all_edges_for_skill(skill_id) |> Enum.map(&decode_edge/1)}
    rescue
      e ->
        Logger.error("[Graph] get_all_edges_for_skill failed: #{Exception.message(e)}")
        {:ok, []}
    end
  end

  def get_outbound_edges_for_decision(decision_id) do
    try do
      {:ok, Native.get_outbound_edges_for_decision(decision_id) |> Enum.map(&decode_edge/1)}
    rescue
      e ->
        Logger.error("[Graph] get_outbound_edges_for_decision failed: #{Exception.message(e)}")
        {:ok, []}
    end
  end

  @doc """
  Flips enforcement_active on all NIF edges outbound from `decision_id`, then
  persists the change to the DB in a background task.

  Called from `Genieos.Decisions.Changes.AcceptSideEffects` when an ADR is
  accepted. The NIF update is synchronous (so the current request sees it
  immediately); the DB update is async.
  """
  def set_enforcement_active_for_decision(decision_id, active) do
    try do
      Native.set_enforcement_active_for_decision(decision_id, active)
    rescue
      e ->
        Logger.error(
          "[Graph] set_enforcement_active_for_decision failed: #{Exception.message(e)}"
        )
    end

    # Persist to DB so the Loader rebuilds correctly after a restart.
    # The notifier fires for each update but update_edge_enforcement is idempotent.
    Task.start(fn ->
      Genieos.Graph.Edge
      |> Ash.Query.filter(source_id: decision_id)
      |> Ash.bulk_update(:update, %{enforcement_active: active},
        authorize?: false,
        return_errors?: false
      )
    end)

    :ok
  end

  def node_count do
    try do
      Native.node_count()
    rescue
      _ -> 0
    end
  end

  def edge_count do
    try do
      Native.edge_count()
    rescue
      _ -> 0
    end
  end

  # ── Encode / decode ───────────────────────────────────────────────────────

  defp encode_edge(%Genieos.Graph.Edge{} = edge) do
    %{
      id: edge.id,
      source_id: edge.source_id,
      target_id: edge.target_id,
      edge_type: Atom.to_string(edge.edge_type),
      enforcement_active: edge.enforcement_active,
      meta: Jason.encode!(edge.metadata || %{})
    }
  end

  defp decode_edge(raw) do
    %{
      id: raw.id,
      source_id: raw.source_id,
      target_id: raw.target_id,
      edge_type: String.to_existing_atom(raw.edge_type),
      enforcement_active: raw.enforcement_active,
      metadata: Jason.decode!(raw.meta)
    }
  end
end
