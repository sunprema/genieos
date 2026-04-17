defmodule Genieos.Graph.ImpactQuery do
  @moduledoc """
  Enriches outbound NIF edges for a decision with skill display data.

  Fetches all edges where source_id == decision_id from the in-memory graph
  (both active and inactive), then does a single DB query to resolve skill
  names and statuses for display.
  """

  require Ash.Query
  require Logger

  @doc """
  Returns enriched edges for `decision_id`, sorted by skill_name then edge_type
  for stable rendering order.

  Each result map has:
    - `id`                — edge UUID
    - `edge_type`         — atom: :precondition | :constraint | :audit | :approval
    - `enforcement_active` — boolean
    - `skill_id`          — target skill UUID
    - `skill_name`        — display name from DB (falls back to raw UUID on miss)
    - `skill_status`      — atom from DB (falls back to :unknown on miss)

  Returns `{:ok, []}` on NIF error (fail-open per CLAUDE.md §4.7).
  """
  def run(decision_id) do
    with {:ok, edges} <- Genieos.Graph.get_outbound_edges_for_decision(decision_id) do
      skill_ids = edges |> Enum.map(& &1.target_id) |> Enum.uniq()
      skills_by_id = fetch_skills(skill_ids)

      enriched =
        edges
        |> Enum.map(fn edge ->
          skill =
            Map.get(skills_by_id, edge.target_id, %{
              name: edge.target_id,
              status: :unknown
            })

          %{
            id: edge.id,
            edge_type: edge.edge_type,
            enforcement_active: edge.enforcement_active,
            skill_id: edge.target_id,
            skill_name: skill.name,
            skill_status: skill.status
          }
        end)
        |> Enum.sort_by(&{&1.skill_name, to_string(&1.edge_type)})

      {:ok, enriched}
    end
  end

  defp fetch_skills([]), do: %{}

  defp fetch_skills(ids) do
    Genieos.Skills.Skill
    |> Ash.Query.filter(id in ^ids)
    |> Ash.read!(authorize?: false)
    |> Map.new(&{&1.id, &1})
  rescue
    e ->
      Logger.error("[ImpactQuery] fetch_skills failed: #{Exception.message(e)}")
      %{}
  end
end
