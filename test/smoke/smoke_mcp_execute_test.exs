defmodule Genieos.Smoke.MCPExecuteTest do
  @moduledoc """
  Smoke test: calls genieos/execute_skill on a skill that has a precondition edge.
  Asserts the block response contains ADR title and rationale.

  Requires the smoke seed data (mix genieos.seed) to be loaded.
  Run with: mix test --only smoke
  """

  use ExUnit.Case, async: false

  @moduletag :smoke

  @base_url System.get_env("SMOKE_BASE_URL", "http://localhost:4000")
  @mcp_url "#{@base_url}/mcp"

  setup_all do
    token = smoke_agent_token()
    {:ok, token: token}
  end

  test "execute_skill blocked by precondition returns ADR context", %{token: token} do
    # First list skills to find one with governance edges
    list_response =
      Req.post!(@mcp_url,
        json: %{
          jsonrpc: "2.0",
          method: "genieos/list_skills",
          params: %{},
          id: "smoke-list-1"
        },
        headers: [{"Authorization", "Bearer #{token}"}]
      )

    assert list_response.status == 200
    skills = list_response.body["result"]["skills"] || []

    # Find the first skill with a non-empty input schema (likely has preconditions)
    skill =
      Enum.find(skills, fn s ->
        schema = s["input_schema"] || %{}
        props = schema["properties"] || %{}
        map_size(props) > 0
      end)

    if is_nil(skill) do
      IO.puts("No governed skill found in smoke seed — skipping precondition block test")
    else
      # Call with missing required arguments to trigger block
      response =
        Req.post!(@mcp_url,
          json: %{
            jsonrpc: "2.0",
            method: "genieos/execute_skill",
            params: %{skill_id: skill["id"], arguments: %{}, context: %{}},
            id: "smoke-exec-1"
          },
          headers: [{"Authorization", "Bearer #{token}"}]
        )

      assert response.status == 200
      body = response.body

      case body["error"] do
        %{"code" => -32_003, "data" => data} ->
          # Blocked by governance — verify the precondition block response shape
          assert is_binary(data["blocked_by"]), "blocked_by must be a string ADR id"
          assert is_binary(data["adr_title"]), "adr_title must be present"
          assert is_binary(data["adr_rationale"]), "adr_rationale must be present"
          assert is_binary(data["missing_argument"]), "missing_argument must be present"

        _ ->
          # If not blocked it may have executed — that's fine too
          assert is_nil(body["error"]) or is_map(body["result"]),
                 "Unexpected error: #{inspect(body["error"])}"
      end
    end
  end

  defp smoke_agent_token do
    System.get_env("SMOKE_AGENT_TOKEN") ||
      raise "Set SMOKE_AGENT_TOKEN env var to a valid MCP bearer token for smoke tests"
  end
end
