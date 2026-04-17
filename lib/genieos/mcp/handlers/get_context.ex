defmodule Genieos.MCP.Handlers.GetContext do
  @moduledoc """
  `genieos/get_context` — retrieves a context skill document by id or slugified name.

  Agents call this before executing skills that require a specific context
  to have been read (enforced via precondition governance edges with `context_skill_id`).
  """

  @behaviour Genieos.MCP.Handler

  require Ash.Query

  @impl true
  def handle(%{"topic" => topic}, _agent) do
    case find_context_skill(topic) do
      nil ->
        {:error, -32_602, "Context skill not found: #{topic}"}

      skill ->
        {:ok,
         %{
           id: skill.id,
           name: skill.name,
           description: skill.description,
           guidance_markdown: skill.guidance,
           guidance_html: MDEx.to_html!(skill.guidance || "")
         }}
    end
  end

  def handle(_params, _agent) do
    {:error, -32_602, "Missing required parameter: topic"}
  end

  defp find_context_skill(topic) do
    case Ash.get(Genieos.Skills.Skill, topic, authorize?: false) do
      {:ok, %{skill_type: :context} = skill} ->
        skill

      _ ->
        slug = topic |> String.downcase() |> String.replace(" ", "_")

        Genieos.Skills.Skill
        |> Ash.Query.filter(skill_type == :context and name == ^slug and status == :certified)
        |> Ash.read_one(authorize?: false)
        |> case do
          {:ok, skill} -> skill
          _ -> nil
        end
    end
  end
end
