defmodule Genieos.MCP.Handlers.GetApprovalStatus do
  @moduledoc """
  `genieos/get_approval_status` — returns the current status of a pending
  approval request. Agents poll this after receiving `pending_approval`.
  """

  @behaviour Genieos.MCP.Handler

  @impl true
  def handle(%{"request_id" => request_id}, _agent) do
    case Genieos.MCP.get_approval_request(request_id, authorize?: false) do
      {:ok, request} ->
        {:ok,
         %{
           request_id: request.id,
           status: request.status,
           skill_id: request.skill_id,
           adr_id: request.adr_id,
           approver_roles: request.approver_roles,
           expires_at: DateTime.to_iso8601(request.expires_at),
           resolved_at:
             if(request.resolved_at, do: DateTime.to_iso8601(request.resolved_at), else: nil)
         }}

      {:error, _} ->
        {:error, -32_602, "Approval request not found: #{request_id}"}
    end
  end

  def handle(_params, _agent) do
    {:error, -32_602, "Missing required parameter: request_id"}
  end
end
