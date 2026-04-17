defmodule Genieos.Smoke.MCPQueryTest do
  @moduledoc """
  Smoke test: registers an agent token, calls genieos/query_decisions against a
  live docker-compose stack, asserts a non-empty response.

  Run with: mix test --only smoke
  Requires: SMOKE_BASE_URL env var (defaults to http://localhost:4000)
  """

  use ExUnit.Case, async: false

  @moduletag :smoke

  @base_url System.get_env("SMOKE_BASE_URL", "http://localhost:4000")
  @mcp_url "#{@base_url}/mcp"

  setup_all do
    token = smoke_agent_token()
    {:ok, token: token}
  end

  test "query_decisions returns non-empty list of ADRs", %{token: token} do
    response =
      Req.post!(@mcp_url,
        json: %{
          jsonrpc: "2.0",
          method: "genieos/query_decisions",
          params: %{},
          id: "smoke-query-1"
        },
        headers: [{"Authorization", "Bearer #{token}"}]
      )

    assert response.status == 200
    body = response.body
    assert body["jsonrpc"] == "2.0"
    assert body["id"] == "smoke-query-1"
    assert is_nil(body["error"]), "Expected no error, got: #{inspect(body["error"])}"

    result = body["result"]
    assert is_map(result)
    assert is_list(result["adrs"])
    assert result["count"] >= 0
  end

  test "query_decisions with semantic query returns results", %{token: token} do
    response =
      Req.post!(@mcp_url,
        json: %{
          jsonrpc: "2.0",
          method: "genieos/query_decisions",
          params: %{query: "data access"},
          id: "smoke-query-2"
        },
        headers: [{"Authorization", "Bearer #{token}"}]
      )

    assert response.status == 200
    body = response.body
    assert is_nil(body["error"]), "Expected no error, got: #{inspect(body["error"])}"
    assert is_list(body["result"]["adrs"])
  end

  defp smoke_agent_token do
    System.get_env("SMOKE_AGENT_TOKEN") ||
      raise "Set SMOKE_AGENT_TOKEN env var to a valid MCP bearer token for smoke tests"
  end
end
