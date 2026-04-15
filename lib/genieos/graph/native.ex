defmodule Genieos.Graph.Native do
  use Rustler, otp_app: :genieos, crate: "genieos_graph"

  @doc """
  No-op ping function — verifies the NIF is loaded and callable.
  Returns `:ok`.
  """
  def ping(), do: :erlang.nif_error(:nif_not_loaded)
end
