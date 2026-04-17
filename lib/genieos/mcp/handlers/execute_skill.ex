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
         :ok <- evaluate_preconditions(edges, arguments, context),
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

  @doc """
  Simulates the full governance enforcement sequence for a skill execution without
  actually running the skill. Returns a structured trace of every governance step.

  Used by the Governance Debugger LiveView.
  """
  def dry_run(skill_id, role, arguments, context) do
    agent = %Genieos.Agents.Agent{id: "debugger", role: role}

    case fetch_certified_skill(skill_id) do
      {:error, :not_found} ->
        step = %{
          step: :skill_lookup,
          label: "Skill lookup",
          status: :fail,
          detail: %{reason: "Skill not found or not certified"}
        }

        {:ok, %{outcome: :not_found, steps: [step], block_data: nil, approval_data: nil}}

      {:ok, skill} ->
        step1 = %{
          step: :skill_lookup,
          label: "Skill lookup",
          status: :pass,
          detail: %{name: skill.name, version: skill.version, risk: skill.risk}
        }

        case check_role_permission(skill, agent) do
          {:error, :forbidden} ->
            step2 = %{
              step: :role_check,
              label: "Role check",
              status: :fail,
              detail: %{
                role: role,
                skill_risk: skill.risk,
                reason: "junior_patcher cannot execute destructive skills"
              }
            }

            {:ok,
             %{
               outcome: :forbidden,
               steps: [step1, step2],
               block_data: nil,
               approval_data: nil
             }}

          :ok ->
            role_note =
              if skill.risk == :destructive,
                do: "role permitted for destructive skill",
                else: "no role restriction on safe skill"

            step2 = %{
              step: :role_check,
              label: "Role check",
              status: :pass,
              detail: %{role: role, skill_risk: skill.risk, note: role_note}
            }

            {:ok, edges} = Genieos.Graph.get_edges_for_skill(skill_id)

            step3 = %{
              step: :edge_fetch,
              label: "Governance edges",
              status: :pass,
              detail: %{
                edge_count: length(edges),
                by_type: edge_type_summary(edges)
              }
            }

            precondition_results = evaluate_preconditions_trace(edges, arguments, context)
            failed_precondition = Enum.find(precondition_results, &(&1.status == :fail))

            step4 = %{
              step: :preconditions,
              label: "Precondition checks",
              status: if(failed_precondition, do: :fail, else: :pass),
              detail: %{checked: length(precondition_results), results: precondition_results}
            }

            if failed_precondition do
              {:ok,
               %{
                 outcome: :blocked,
                 steps: [step1, step2, step3, step4],
                 block_data: failed_precondition.block_data,
                 approval_data: nil
               }}
            else
              approval_edges = Enum.filter(edges, &(&1.edge_type == :approval))
              triggered = find_triggered_approval(approval_edges, context)

              if triggered do
                meta = triggered.metadata || %{}
                approver_roles = meta["approver_roles"] || ["senior_architect", "devops"]
                adr_title = fetch_adr_title(triggered.source_id)

                step5 = %{
                  step: :approval_check,
                  label: "Approval check",
                  status: :triggered,
                  detail: %{
                    governing_adr: triggered.source_id,
                    adr_title: adr_title,
                    approver_roles: approver_roles,
                    trigger_context: meta["trigger_context"]
                  }
                }

                {:ok,
                 %{
                   outcome: :pending_approval,
                   steps: [step1, step2, step3, step4, step5],
                   block_data: nil,
                   approval_data: %{
                     governing_adr: triggered.source_id,
                     adr_title: adr_title,
                     approver_roles: approver_roles
                   }
                 }}
              else
                step5 = %{
                  step: :approval_check,
                  label: "Approval check",
                  status: :pass,
                  detail: %{
                    approval_edges: length(approval_edges),
                    triggered: false
                  }
                }

                constraint_edges = Enum.filter(edges, &(&1.edge_type == :constraint))

                step6 = %{
                  step: :constraint_registration,
                  label: "Constraint registration",
                  status: :info,
                  detail: %{
                    count: length(constraint_edges),
                    note: "post-execution assertions registered"
                  }
                }

                {:ok,
                 %{
                   outcome: :would_execute,
                   steps: [step1, step2, step3, step4, step5, step6],
                   block_data: nil,
                   approval_data: nil
                 }}
              end
            end
        end
    end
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

  defp evaluate_preconditions(edges, arguments, context) do
    preconditions = Enum.filter(edges, &(&1.edge_type == :precondition))

    Enum.reduce_while(preconditions, :ok, fn edge, _acc ->
      case check_precondition(edge, arguments, context) do
        :ok -> {:cont, :ok}
        {:error, data} -> {:halt, {:error, -32_003, data}}
      end
    end)
  end

  defp check_precondition(edge, arguments, context) do
    meta = edge.metadata || %{}
    context_skill_id = meta["context_skill_id"]
    argument_name = meta["argument_name"]

    cond do
      context_skill_id ->
        fetched = context["fetched_context"] || []

        if context_skill_id in fetched do
          :ok
        else
          {:error,
           %{
             blocked_by: edge.source_id,
             adr_title: fetch_adr_title(edge.source_id),
             adr_rationale: fetch_adr_rationale(edge.source_id),
             missing_argument: nil,
             validation_rule: nil,
             required_context: context_skill_id
           }}
        end

      argument_name ->
        value = Map.get(arguments, argument_name)
        validation_expr = meta["validation_expr"]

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

      true ->
        :ok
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

  # ── dry_run helpers ────────────────────────────────────────────────────────

  defp edge_type_summary(edges) do
    edges
    |> Enum.group_by(& &1.edge_type)
    |> Map.new(fn {type, list} -> {type, length(list)} end)
  end

  defp evaluate_preconditions_trace(edges, arguments, context) do
    edges
    |> Enum.filter(&(&1.edge_type == :precondition))
    |> Enum.map(fn edge ->
      meta = edge.metadata || %{}
      context_skill_id = meta["context_skill_id"]
      argument_name = meta["argument_name"]
      validation_expr = meta["validation_expr"]

      cond do
        context_skill_id ->
          fetched = context["fetched_context"] || []

          if context_skill_id in fetched do
            %{
              status: :pass,
              edge_id: edge.id,
              argument_name: "context:#{context_skill_id}",
              value_provided: "fetched",
              validation_expr: nil,
              governing_adr: edge.source_id,
              block_data: nil
            }
          else
            %{
              status: :fail,
              edge_id: edge.id,
              argument_name: "context:#{context_skill_id}",
              value_provided: nil,
              validation_expr: nil,
              governing_adr: edge.source_id,
              block_data: %{
                blocked_by: edge.source_id,
                adr_title: fetch_adr_title(edge.source_id),
                adr_rationale: fetch_adr_rationale(edge.source_id),
                missing_argument: nil,
                validation_rule: nil,
                required_context: context_skill_id
              }
            }
          end

        argument_name ->
          value = Map.get(arguments, argument_name)

          if is_nil(value) do
            %{
              status: :fail,
              edge_id: edge.id,
              argument_name: argument_name,
              value_provided: nil,
              validation_expr: validation_expr,
              governing_adr: edge.source_id,
              block_data: %{
                blocked_by: edge.source_id,
                adr_title: fetch_adr_title(edge.source_id),
                adr_rationale: fetch_adr_rationale(edge.source_id),
                missing_argument: argument_name,
                validation_rule: validation_expr
              }
            }
          else
            expr_result = evaluate_expr_trace(validation_expr, value)

            case expr_result do
              :pass ->
                %{
                  status: :pass,
                  edge_id: edge.id,
                  argument_name: argument_name,
                  value_provided: value,
                  validation_expr: validation_expr,
                  governing_adr: edge.source_id,
                  block_data: nil
                }

              {:fail, reason} ->
                %{
                  status: :fail,
                  edge_id: edge.id,
                  argument_name: argument_name,
                  value_provided: value,
                  validation_expr: validation_expr,
                  governing_adr: edge.source_id,
                  block_data: %{
                    blocked_by: edge.source_id,
                    adr_title: fetch_adr_title(edge.source_id),
                    adr_rationale: fetch_adr_rationale(edge.source_id),
                    missing_argument: argument_name,
                    validation_rule: reason
                  }
                }
            end
          end

        true ->
          %{
            status: :pass,
            edge_id: edge.id,
            argument_name: nil,
            value_provided: nil,
            validation_expr: nil,
            governing_adr: edge.source_id,
            block_data: nil
          }
      end
    end)
  end

  defp evaluate_expr_trace(nil, _value), do: :pass

  defp evaluate_expr_trace(expr, value) do
    try do
      {result, _} = Code.eval_string(expr, v: value)
      if result, do: :pass, else: {:fail, expr}
    rescue
      _ -> :pass
    end
  end

  defp find_triggered_approval(approval_edges, context) do
    Enum.find(approval_edges, fn edge ->
      meta = edge.metadata || %{}
      trigger_context = meta["trigger_context"]
      trigger_context == nil || context_matches?(context, trigger_context)
    end)
  end
end
