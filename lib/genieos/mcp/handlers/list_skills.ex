defmodule Genieos.MCP.Handlers.ListSkills do
  @moduledoc """
  `genieos/list_skills` — returns certified skills, optionally filtered by
  `risk` or `execution_type`.
  """

  @behaviour Genieos.MCP.Handler

  require Ash.Query

  @impl true
  def handle(params, _agent) do
    risk_filter = params["risk"]
    type_filter = params["execution_type"]

    query =
      Genieos.Skills.Skill
      |> Ash.Query.filter(status == :certified)

    query =
      if risk_filter do
        Ash.Query.filter(query, risk == ^String.to_existing_atom(risk_filter))
      else
        query
      end

    query =
      if type_filter do
        Ash.Query.filter(query, execution_type == ^String.to_existing_atom(type_filter))
      else
        query
      end

    case Ash.read(query, authorize?: false) do
      {:ok, skills} ->
        {:ok, %{skills: Enum.map(skills, &format_skill/1), count: length(skills)}}

      {:error, reason} ->
        {:error, -32_602, "Query failed: #{inspect(reason)}"}
    end
  rescue
    ArgumentError ->
      {:error, -32_602, "Invalid filter value — risk must be 'safe' or 'destructive'"}
  end

  defp format_skill(skill) do
    %{
      id: skill.id,
      name: skill.name,
      description: skill.description,
      version: skill.version,
      skill_type: skill.skill_type,
      risk: skill.risk,
      execution_type: skill.execution_type,
      input_schema: skill.input_schema,
      executions: skill.executions,
      success_rate: nil,
      guidance: skill.guidance
    }
  end
end
