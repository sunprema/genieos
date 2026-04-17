defmodule GenieosWeb.MCPController do
  @moduledoc """
  HTTP entry point for the MCP JSON-RPC 2.0 endpoint.

  All requests arrive as `POST /mcp`. The `:mcp` pipeline in the router runs
  `AuthPlug` before this controller — the agent is available in
  `conn.assigns.mcp_agent`.

  This controller is responsible only for:
  - Parsing the JSON-RPC envelope
  - Delegating to `Genieos.MCP.Router`
  - Wrapping the result back in the JSON-RPC envelope
  """

  use GenieosWeb, :controller

  require Logger

  # Standard JSON-RPC error codes
  @parse_error -32_700
  @invalid_request -32_600

  def handle(conn, _params) do
    agent = conn.assigns.mcp_agent

    with {:ok, request} <- parse_request(conn),
         :ok <- validate_jsonrpc(request) do
      request_id = Map.get(request, "id")

      case Genieos.MCP.Router.dispatch(request, agent) do
        {:ok, result} ->
          json(conn, %{jsonrpc: "2.0", result: result, id: request_id})

        {:error, code, data} when is_binary(data) ->
          json(conn, %{
            jsonrpc: "2.0",
            error: %{code: code, message: data},
            id: request_id
          })

        {:error, code, data} when is_map(data) ->
          json(conn, %{
            jsonrpc: "2.0",
            error: %{code: code, message: error_message(code), data: data},
            id: request_id
          })
      end
    else
      {:error, :parse_error} ->
        json(conn, %{
          jsonrpc: "2.0",
          error: %{code: @parse_error, message: "Parse error — malformed JSON"},
          id: nil
        })

      {:error, :invalid_request, request_id} ->
        json(conn, %{
          jsonrpc: "2.0",
          error: %{code: @invalid_request, message: "Invalid request — missing jsonrpc or method"},
          id: request_id
        })
    end
  end

  # ── Private helpers ───────────────────────────────────────────────────────

  defp parse_request(conn) do
    case conn.body_params do
      %Plug.Conn.Unfetched{} ->
        with {:ok, body, _conn} <- read_body(conn),
             {:ok, map} when is_map(map) <- Jason.decode(body) do
          {:ok, map}
        else
          _ -> {:error, :parse_error}
        end

      params when is_map(params) ->
        {:ok, params}

      _ ->
        {:error, :parse_error}
    end
  end

  defp validate_jsonrpc(%{"jsonrpc" => "2.0", "method" => _}), do: :ok

  defp validate_jsonrpc(request) do
    {:error, :invalid_request, Map.get(request, "id")}
  end

  defp error_message(-32_001), do: "Unauthorized"
  defp error_message(-32_002), do: "Rate limited"
  defp error_message(-32_003), do: "Execution blocked by governance"
  defp error_message(-32_004), do: "Approval pending"
  defp error_message(-32_600), do: "Invalid request"
  defp error_message(-32_601), do: "Method not found"
  defp error_message(-32_602), do: "Invalid params"
  defp error_message(-32_603), do: "Internal error"
  defp error_message(-32_700), do: "Parse error"
  defp error_message(code), do: "Error #{code}"
end
