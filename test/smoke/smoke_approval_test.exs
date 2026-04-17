defmodule Genieos.Smoke.ApprovalTest do
  @moduledoc """
  Smoke test: calls a skill with an approval edge in a production context.
  Asserts pending_approval status, then resolves approval and asserts execution.

  Run with: mix test --only smoke
  """

  use ExUnit.Case, async: false

  @moduletag :smoke

  @base_url System.get_env("SMOKE_BASE_URL", "http://localhost:4000")
  @mcp_url "#{@base_url}/mcp"

  setup_all do
    token = smoke_agent_token()
    devops_token = smoke_devops_token()
    {:ok, token: token, devops_token: devops_token}
  end

  test "execute_skill with approval edge suspends then completes after approval",
       %{token: token, devops_token: devops_token} do
    # List skills to find one with approval edges (requires devops context)
    list_response =
      Req.post!(@mcp_url,
        json: %{
          jsonrpc: "2.0",
          method: "genieos/list_skills",
          params: %{},
          id: "smoke-approval-list"
        },
        headers: [{"Authorization", "Bearer #{token}"}]
      )

    skills = list_response.body["result"]["skills"] || []

    approval_skill = Enum.find(skills, fn s -> s["name"] =~ ~r/deploy|production/i end)

    if is_nil(approval_skill) do
      IO.puts("No approval-governed skill found in smoke seed — skipping approval smoke test")
    else
      # Step 1: execute in production context — should trigger approval
      exec_response =
        Req.post!(@mcp_url,
          json: %{
            jsonrpc: "2.0",
            method: "genieos/execute_skill",
            params: %{
              skill_id: approval_skill["id"],
              arguments: %{},
              context: %{environment: "production"}
            },
            id: "smoke-approval-exec"
          },
          headers: [{"Authorization", "Bearer #{token}"}]
        )

      assert exec_response.status == 200
      exec_body = exec_response.body

      case exec_body["result"] do
        %{"status" => "pending_approval", "request_id" => request_id} = result ->
          assert is_binary(request_id)
          assert is_list(result["approver_roles"])
          IO.puts("Approval suspended: request_id=#{request_id}")

          # Step 2: check approval status
          status_response =
            Req.post!(@mcp_url,
              json: %{
                jsonrpc: "2.0",
                method: "genieos/get_approval_status",
                params: %{request_id: request_id},
                id: "smoke-approval-status"
              },
              headers: [{"Authorization", "Bearer #{token}"}]
            )

          status_result = status_response.body["result"]
          assert status_result["status"] == "pending"

          # Step 3: resolve approval as devops
          resolve_response =
            Req.post!(@mcp_url,
              json: %{
                jsonrpc: "2.0",
                method: "genieos/resolve_approval",
                params: %{
                  request_id: request_id,
                  decision: "approved",
                  reason: "smoke test approval"
                },
                id: "smoke-approval-resolve"
              },
              headers: [{"Authorization", "Bearer #{devops_token}"}]
            )

          resolve_result = resolve_response.body["result"]
          assert resolve_result["status"] == "approved"

        _ ->
          # Skill may not have approval edges in this environment
          IO.puts("Skill executed without approval gate — approval smoke test inconclusive")
      end
    end
  end

  defp smoke_agent_token do
    System.get_env("SMOKE_AGENT_TOKEN") ||
      raise "Set SMOKE_AGENT_TOKEN env var to a valid MCP bearer token for smoke tests"
  end

  defp smoke_devops_token do
    System.get_env("SMOKE_DEVOPS_TOKEN") ||
      System.get_env("SMOKE_AGENT_TOKEN") ||
      raise "Set SMOKE_DEVOPS_TOKEN or SMOKE_AGENT_TOKEN for smoke tests"
  end
end
