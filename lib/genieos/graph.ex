defmodule Genieos.Graph do
  @moduledoc """
  Stub for the Rust NIF graph engine.

  This module will be replaced in Slice 5 with the full NIF wrapper backed by
  `Genieos.Graph.Native`. All functions here are no-ops that return `:ok`.
  """

  @doc "Activate or deactivate all governance edges outbound from a decision."
  def set_enforcement_active_for_decision(_decision_id, _active), do: :ok
end
