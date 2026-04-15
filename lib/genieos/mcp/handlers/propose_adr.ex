defmodule Genieos.MCP.Handlers.ProposeAdr do
  @moduledoc """
  `genieos/propose_adr` — creates a new ADR in `:proposed` status on behalf of
  an AI agent.

  Conflict check: runs semantic search against existing ADRs. If any **locked**
  ADRs exceed the similarity threshold, the proposal is rejected and the
  conflicting ADRs are returned so the agent can self-correct. Non-locked
  conflicts are returned as informational warnings but do not block creation.
  """

  @behaviour Genieos.MCP.Handler

  require Logger

  @impl true
  def handle(params, agent) do
    with :ok <- validate_params(params) do
      title = params["title"]
      decision_statement = params["decision_statement"]
      rationale = params["rationale"]
      alternatives = params["alternatives_considered"]
      module = params["module"]
      tags = params["tags"] || []

      conflicts =
        Genieos.Search.conflict_check(%{
          title: title,
          decision_statement: decision_statement
        })

      locked_conflicts = Enum.filter(conflicts, &Map.get(&1, :locked, false))

      if locked_conflicts != [] do
        {:ok,
         %{
           status: "rejected",
           reason: "Conflicts with locked architectural decisions",
           conflicts: Enum.map(locked_conflicts, &format_conflict/1)
         }}
      else
        case create_adr(title, decision_statement, rationale, alternatives, module, tags, agent) do
          {:ok, adr} ->
            warnings =
              if conflicts != [],
                do: Enum.map(conflicts, &format_conflict/1),
                else: []

            log_audit(agent, adr, conflicts)

            {:ok,
             %{
               status: "proposed",
               adr_id: adr.id,
               title: adr.title,
               warnings: warnings
             }}

          {:error, reason} ->
            Logger.error("[ProposeAdr] create_adr failed: #{inspect(reason)}")
            {:error, -32_602, "Failed to create ADR: #{inspect(reason)}"}
        end
      end
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp validate_params(params) do
    required = ["title", "decision_statement", "rationale"]

    missing = Enum.filter(required, &(not Map.has_key?(params, &1)))

    if missing == [] do
      :ok
    else
      {:error, -32_602, "Missing required params: #{Enum.join(missing, ", ")}"}
    end
  end

  defp create_adr(title, decision_statement, rationale, alternatives, module, tags, agent) do
    attrs = %{
      title: title,
      decision_statement: decision_statement,
      rationale: rationale,
      author: agent.id,
      tags: tags
    }

    attrs =
      if alternatives, do: Map.put(attrs, :alternatives_considered, alternatives), else: attrs

    attrs = if module, do: Map.put(attrs, :module, module), else: attrs

    Genieos.Decisions.create_adr(attrs, actor: agent)
  end

  defp format_conflict(conflict) do
    %{
      adr_id: Map.get(conflict, :id) || Map.get(conflict, :adr_id),
      adr_title: Map.get(conflict, :title) || Map.get(conflict, :adr_title),
      similarity_score: Map.get(conflict, :similarity_score),
      locked: Map.get(conflict, :locked, false)
    }
  end

  defp log_audit(agent, adr, conflicts) do
    outcome = if conflicts != [], do: :flagged, else: :success

    Task.start(fn ->
      Genieos.Audit.log(%{
        agent_id: agent.id,
        action: :propose,
        target_id: adr.id,
        target_type: :adr,
        outcome: outcome,
        governed_by: [],
        invocation_context: %{conflict_count: length(conflicts)}
      })
    end)
  end
end
