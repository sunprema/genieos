defmodule Genieos.Graph.Supervisor do
  @moduledoc """
  Supervises the graph loader task. If the loader crashes (e.g. transient DB
  error at startup), this supervisor restarts it so the in-memory graph is
  re-populated from the database.
  """

  use Supervisor

  def start_link(opts) do
    Supervisor.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    children = [Genieos.Graph.Loader]
    Supervisor.init(children, strategy: :one_for_one)
  end
end
