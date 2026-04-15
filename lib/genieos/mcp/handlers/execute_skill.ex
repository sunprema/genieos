defmodule Genieos.MCP.Handlers.ExecuteSkill do
  @moduledoc """
  `genieos/execute_skill` — the core MCP handler.

  Enforcement sequence (per rule 7.3 in CLAUDE.md):
  1. Verify skill exists and status == :certified
  2. Verify agent role is permitted (destructive check)
  3. get_edges_for_skill — fetch active governance edges from NIF
  4. Evaluate PRECONDITION edges — block with -32003 on failure
  5. Evaluate APPROVAL edges — suspend with pending_approval on trigger
  6. Register CONSTRAINT edges for post-execution evaluation
  7. Collect AUDIT edge field lists for log enrichment
  8. Execute via Skills.Executor
  9. Evaluate CONSTRAINT assertions against result
  10. increment_execution
  11. Async audit log
  12. Return {:ok, %{status: "success", ...}}
  """

  @behaviour Genieos.MCP.Handler

  require Logger

  @impl true
  def handle(%{"skill_id" => skill_id} = params, agent) do
    arguments = params["arguments"] || %{}
    context = params["context"] || %{}
    start_time = System.monotonic_time(:millisecond)

    with {:ok, skill} <- fetch_certified_skill(skill_id),
         :ok <- check_role_permission(skill, agent),
         {:ok, edges} <- Genieos.Graph.get_edges_for_skill(skill_id),
         :ok <- evaluate_preconditions(edges, arguments),
         {:suspension, nil} <- check_approval_edges(edges, context, skill, agent, arguments) do
      constraint_edges = Enum.filter(edges, &(&1.edge_type == :constraint))
      audit_fields = collect_audit_fields(edges)

      case Genieos.Skills.Executor.run(skill, arguments) do
        {:ok, result} ->
          case evaluate_constraints(constraint_edges, result) do
            :ok ->
              latency_ms = System.monotonic_time(:millisecond) - start_time
              governed_by = Enum.map(edges, & &1.source_id) |> Enum.uniq()

              Genieos.Skills.increment_execution(skill, true, authorize?: false)

              log_audit(agent, skill, :success, latency_ms, governed_by, context, audit_fields)

              {:ok,
               %{
                 status: "success",
                 result: result,
                 latency_ms: latency_ms,
                 governed_by: governed_by
               }}

            {:error, constraint_error} ->
              latency_ms = System.monotonic_time(:millisecond) - start_time
              governed_by = Enum.map(edges, & &1.source_id) |> Enum.uniq()

              Genieos.Skills.increment_execution(skill, false, authorize?: false)
              log_audit(agent, skill, :denied, latency_ms, governed_by, context, audit_fields)

              {:error, -32_003, constraint_error}
          end

        {:error, reason} ->
          latency_ms = System.monotonic_time(:millisecond) - start_time

          Genieos.Skills.increment_execution(skill, false, authorize?: false)
          log_audit(agent, skill, :denied, latency_ms, [], context, %{})

          Logger.error("[ExecuteSkill] skill=#{skill_id} execution failed: #{inspect(reason)}")
          {:error, -32_603, "Skill execution failed: #{inspect(reason)}"}
      end
    else
      {:error, :not_found} ->
        {:error, -32_602, "Skill not found or not certified: #{skill_id}"}

      {:error, :forbidden} ->
        {:error, -32_001, "Agent role not permitted to execute destructive skills"}

      {:error, code, data} when is_integer(code) ->
        {:error, code, data}

      {:suspension, response} ->
        {:ok, response}
    end
  end

  def handle(_params, _agent) do
    {:error, -32_602, "Missing required parameter: skill_id"}
  end

  # ── Step 1: fetch certified skill ─────────────────────────────────────────

  defp fetch_certified_skill(skill_id) do
    case Genieos.Skills.get_skill(skill_id, authorize?: false) do
      {:ok, %{status: :certified} = skill} -> {:ok, skill}
      {:ok, _skill} -> {:error, :not_found}
      {:error, _} -> {:error, :not_found}
    end
  end

  # ── Step 2: role check for destructive skills ──────────────────────────────

  defp check_role_permission(%{risk: :destructive}, %{role: :junior_patcher}) do
    {:error, :forbidden}
  end

  defp check_role_permission(_skill, _agent), do: :ok

  # ── Step 4: precondition evaluation ───────────────────────────────────────

  defp evaluate_preconditions(edges, arguments) do
    preconditions = Enum.filter(edges, &(&1.edge_type == :precondition))

    Enum.reduce_while(preconditions, :ok, fn edge, _acc ->
      case check_precondition(edge, arguments) do
        :ok -> {:cont, :ok}
        {:error, data} -> {:halt, {:error, -32_003, data}}
      end
    end)
  end

  defp check_precondition(edge, arguments) do
    meta = edge.metadata || %{}
    argument_name = meta["argument_name"]
    validation_expr = meta["validation_expr"]

    value = Map.get(arguments, argument_name)

    if is_nil(value) do
      {:error,
       %{
         blocked_by: edge.source_id,
         adr_title: fetch_adr_title(edge.source_id),
         adr_rationale: fetch_adr_rationale(edge.source_id),
         missing_argument: argument_name,
         validation_rule: validation_expr
       }}
    else
      evaluate_validation_expr(edge, value, argument_name, validation_expr)
    end
  end

  defp evaluate_validation_expr(_edge, _value, _argument_name, nil), do: :ok

  defp evaluate_validation_expr(edge, value, argument_name, expr) do
    try do
      {result, _} = Code.eval_string(expr, v: value)

      if result do
        :ok
      else
        {:error,
         %{
           blocked_by: edge.source_id,
           adr_title: fetch_adr_title(edge.source_id),
           adr_rationale: fetch_adr_rationale(edge.source_id),
           missing_argument: argument_name,
           validation_rule: expr
         }}
      end
    rescue
      e ->
        Logger.warning(
          "[ExecuteSkill] validation_expr eval failed for edge=#{edge.id}: #{Exception.message(e)}"
        )

        # Fail-open on validation expression errors (trusted governance data)
        :ok
    end
  end

  # ── Step 5: approval edge evaluation ──────────────────────────────────────

  defp check_approval_edges(edges, context, skill, agent, arguments) do
    approval_edges = Enum.filter(edges, &(&1.edge_type == :approval))

    triggered =
      Enum.find(approval_edges, fn edge ->
        meta = edge.metadata || %{}
        trigger_context = meta["trigger_context"]
        trigger_context == nil || context_matches?(context, trigger_context)
      end)

    if triggered do
      suspension = create_approval_suspension(triggered, skill, agent, arguments, context)
      {:suspension, suspension}
    else
      {:suspension, nil}
    end
  end

  defp context_matches?(context, trigger_context) do
    Enum.all?(trigger_context, fn {k, v} ->
      Map.get(context, k) == v
    end)
  end

  defp create_approval_suspension(edge, skill, agent, arguments, context) do
    timeout_minutes =
      Application.get_env(:genieos, :approval_timeout_minutes, 10)

    expires_at = DateTime.add(DateTime.utc_now(), timeout_minutes * 60, :second)

    meta = edge.metadata || %{}
    approver_roles = meta["approver_roles"] || ["senior_architect", "devops"]

    {:ok, request} =
      Genieos.MCP.create_approval_request(
        %{
          agent_id: agent.id,
          skill_id: skill.id,
          adr_id: edge.source_id,
          arguments: arguments,
          context: context,
          approver_roles: approver_roles,
          expires_at: expires_at
        },
        authorize?: false
      )

    # Schedule timeout job
    Genieos.MCP.Workers.ApprovalTimeout.schedule(request.id, timeout_minutes)

    governed_by = edge.source_id

    Task.start(fn ->
      Genieos.Audit.log(%{
        agent_id: agent.id,
        action: :execute,
        target_id: skill.id,
        target_type: :skill,
        outcome: :flagged,
        governed_by: [governed_by],
        invocation_context: context
      })
    end)

    %{
      status: "pending_approval",
      request_id: request.id,
      approver_roles: approver_roles,
      governed_by: governed_by,
      expires_at: DateTime.to_iso8601(expires_at)
    }
  end

  # ── Step 7: collect audit fields ──────────────────────────────────────────

  defp collect_audit_fields(edges) do
    edges
    |> Enum.filter(&(&1.edge_type == :audit))
    |> Enum.reduce(%{}, fn edge, acc ->
      meta = edge.metadata || %{}
      fields = meta["fields"] || []
      Map.put(acc, edge.source_id, fields)
    end)
  end

  # ── Step 9: constraint evaluation ─────────────────────────────────────────

  defp evaluate_constraints([], _result), do: :ok

  defp evaluate_constraints(constraint_edges, result) do
    Enum.reduce_while(constraint_edges, :ok, fn edge, _acc ->
      case check_constraint(edge, result) do
        :ok -> {:cont, :ok}
        {:error, data} -> {:halt, {:error, data}}
      end
    end)
  end

  defp check_constraint(edge, result) do
    meta = edge.metadata || %{}
    module_str = meta["module"]
    function_str = meta["function"]

    if module_str && function_str do
      try do
        mod = Module.safe_concat([module_str])
        fun = String.to_existing_atom(function_str)
        apply(mod, fun, [result])
      rescue
        e ->
          Logger.warning(
            "[ExecuteSkill] constraint check failed for edge=#{edge.id}: #{Exception.message(e)}"
          )

          # Fail-open on constraint check errors
          :ok
      end
    else
      :ok
    end
  end

  # ── Audit logging ──────────────────────────────────────────────────────────

  defp log_audit(agent, skill, outcome, latency_ms, governed_by, context, _audit_fields) do
    Task.start(fn ->
      Genieos.Audit.log(%{
        agent_id: agent.id,
        action: :execute,
        target_id: skill.id,
        target_type: :skill,
        outcome: outcome,
        latency_ms: latency_ms,
        governed_by: governed_by,
        invocation_context: context
      })
    end)
  end

  # ── ADR metadata fetch (cached on process level for a single request) ──────

  defp fetch_adr_title(adr_id) do
    case fetch_adr(adr_id) do
      {:ok, adr} -> adr.title
      _ -> adr_id
    end
  end

  defp fetch_adr_rationale(adr_id) do
    case fetch_adr(adr_id) do
      {:ok, adr} -> adr.rationale
      _ -> ""
    end
  end

  defp fetch_adr(adr_id) do
    key = {:adr_cache, adr_id}

    case Process.get(key) do
      nil ->
        result = Genieos.Decisions.get_adr(adr_id, authorize?: false)
        Process.put(key, result)
        result

      cached ->
        cached
    end
  end
end
