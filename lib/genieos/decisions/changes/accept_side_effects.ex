defmodule Genieos.Decisions.Changes.AcceptSideEffects do
  @moduledoc false
  use Ash.Resource.Change

  @impl true
  def change(changeset, _opts, _context) do
    Ash.Changeset.after_action(changeset, fn _changeset, record ->
      Genieos.Graph.set_enforcement_active_for_decision(record.id, true)
      Phoenix.PubSub.broadcast(Genieos.PubSub, "adrs:changed", {:adr_accepted, record})
      {:ok, record}
    end)
  end
end
