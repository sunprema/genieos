defmodule Genieos.MCP.Router do
  @moduledoc """
  Dispatches JSON-RPC 2.0 method calls to the appropriate handler module.

  Receives a validated request map (method, params, id) and the authenticated
  agent struct. Returns `{:ok, result}` or `{:error, code, data}`.
  """

  @handlers %{
    "genieos/query_decisions" => Genieos.MCP.Handlers.QueryDecisions,
    "genieos/list_skills" => Genieos.MCP.Handlers.ListSkills,
    "genieos/execute_skill" => Genieos.MCP.Handlers.ExecuteSkill,
    "genieos/propose_adr" => Genieos.MCP.Handlers.ProposeAdr,
    "genieos/get_approval_status" => Genieos.MCP.Handlers.GetApprovalStatus,
    "genieos/resolve_approval" => Genieos.MCP.Handlers.ResolveApproval
  }

  @doc """
  Dispatches the JSON-RPC method to its handler. Returns the handler result
  directly — the controller is responsible for wrapping in the JSON-RPC envelope.
  """
  def dispatch(%{"method" => method, "params" => params}, agent) do
    case Map.get(@handlers, method) do
      nil ->
        {:error, -32_601, "Method not found: #{method}"}

      handler ->
        handler.handle(params || %{}, agent)
    end
  end

  def dispatch(%{"method" => _method} = request, agent) do
    dispatch(Map.put_new(request, "params", %{}), agent)
  end

  def dispatch(_request, _agent) do
    {:error, -32_600, "Invalid request — missing method field"}
  end
end
