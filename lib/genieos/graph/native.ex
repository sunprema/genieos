defmodule Genieos.Graph.Native do
  use Rustler, otp_app: :genieos, crate: "genieos_graph"

  @doc "No-op ping — verifies the NIF loaded."
  def ping(), do: :erlang.nif_error(:nif_not_loaded)

  def add_node(_id, _node_type, _label), do: :erlang.nif_error(:nif_not_loaded)
  def remove_node(_id), do: :erlang.nif_error(:nif_not_loaded)

  def add_edge(_edge_map), do: :erlang.nif_error(:nif_not_loaded)
  def remove_edge(_edge_id), do: :erlang.nif_error(:nif_not_loaded)
  def update_edge_enforcement(_edge_id, _active), do: :erlang.nif_error(:nif_not_loaded)

  def get_edges_for_skill(_skill_id), do: :erlang.nif_error(:nif_not_loaded)
  def get_all_edges_for_skill(_skill_id), do: :erlang.nif_error(:nif_not_loaded)
  def get_outbound_edges_for_decision(_decision_id), do: :erlang.nif_error(:nif_not_loaded)

  def set_enforcement_active_for_decision(_decision_id, _active),
    do: :erlang.nif_error(:nif_not_loaded)

  def node_count(), do: :erlang.nif_error(:nif_not_loaded)
  def edge_count(), do: :erlang.nif_error(:nif_not_loaded)

  @doc "Test helper — wipes global NIF state. Never call from application code."
  def reset_graph(), do: :erlang.nif_error(:nif_not_loaded)
end
