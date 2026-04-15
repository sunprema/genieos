defmodule Genieos.MCP.Handlers.ResolveApproval do
  @moduledoc """
  `genieos/resolve_approval` — approves or rejects a pending approval request.
  Only senior_architect and devops roles can call this handler; `AuthPlug` does
  not enforce role — authorization is delegated to the Ash policy on
  `ApprovalRequest`.
  """

  @behaviour Genieos.MCP.Handler

  @impl true
  def handle(%{"request_id" => request_id, "resolution" => resolution} = _params, agent)
      when resolution in ["approved", "rejected"] do
    case Genieos.MCP.get_approval_request(request_id, authorize?: false) do
      {:ok, request} ->
        action = String.to_existing_atom(resolution)

        result =
          case action do
            :approved -> Genieos.MCP.approve_request(request, actor: agent)
            :rejected -> Genieos.MCP.reject_request(request, actor: agent)
          end

        case result do
          {:ok, updated} ->
            log_audit(agent, updated, action)

            {:ok,
             %{
               request_id: updated.id,
               status: updated.status,
               resolved_at: DateTime.to_iso8601(updated.resolved_at)
             }}

          {:error, %Ash.Error.Forbidden{}} ->
            {:error, -32_001, "Agent role not permitted to resolve approvals"}

          {:error, reason} ->
            {:error, -32_602, "Failed to resolve: #{inspect(reason)}"}
        end

      {:error, _} ->
        {:error, -32_602, "Approval request not found: #{request_id}"}
    end
  end

  def handle(%{"resolution" => resolution}, _agent)
      when resolution not in ["approved", "rejected"] do
    {:error, -32_602, "resolution must be 'approved' or 'rejected'"}
  end

  def handle(_params, _agent) do
    {:error, -32_602, "Missing required parameters: request_id, resolution"}
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp log_audit(agent, request, action) do
    outcome = if action == :approved, do: :followed, else: :denied

    Task.start(fn ->
      Genieos.Audit.log(%{
        agent_id: agent.id,
        action: :execute,
        target_id: request.skill_id,
        target_type: :skill,
        outcome: outcome,
        governed_by: [request.adr_id],
        invocation_context: %{approval_request_id: request.id}
      })
    end)
  end
end
