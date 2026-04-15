defmodule Genieos.MCP.AuthPlug do
  @moduledoc """
  Authenticates MCP requests via `Authorization: Bearer <external_id>`.

  Steps:
  1. Extract token from the `Authorization` header.
  2. Look up the agent by `external_id`.
  3. Reject if agent status is `:blocked`.
  4. Sliding-window rate limit: 100 requests per 60-second window per token.
     Uses an ETS table (`:mcp_rate_limit`) initialized in `Application.start/2`.
  5. Touch the agent asynchronously (update `last_seen_at`, set status `:active`).
  6. Store the agent in `conn.assigns.mcp_agent`.

  Error responses use JSON-RPC 2.0 error format with the request `id` if available.
  """

  import Plug.Conn

  require Logger

  @rate_limit_table :mcp_rate_limit
  @max_requests 100
  @window_ms 60_000

  def init(opts), do: opts

  def call(conn, _opts) do
    with {:ok, token} <- extract_token(conn),
         {:ok, agent} <- authenticate(token),
         :ok <- check_rate_limit(token) do
      Task.start(fn ->
        Genieos.Agents.touch_agent(agent, authorize?: false)
      end)

      assign(conn, :mcp_agent, agent)
    else
      {:error, :missing_token} ->
        reject(conn, -32_001, "Unauthorized — missing Bearer token", 401)

      {:error, :not_found} ->
        reject(conn, -32_001, "Unauthorized — unknown agent token", 401)

      {:error, :blocked} ->
        reject(conn, -32_001, "Unauthorized — agent is blocked", 403)

      {:error, :rate_limited} ->
        reject(conn, -32_002, "Rate limited — max #{@max_requests} requests per minute", 429)
    end
  end

  # ── Token extraction ──────────────────────────────────────────────────────

  defp extract_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token | _] when token != "" -> {:ok, token}
      _ -> {:error, :missing_token}
    end
  end

  # ── Agent lookup ──────────────────────────────────────────────────────────

  defp authenticate(token) do
    case Genieos.Agents.get_agent_by_external_id(token, authorize?: false) do
      {:ok, %{status: :blocked}} -> {:error, :blocked}
      {:ok, agent} -> {:ok, agent}
      {:error, _} -> {:error, :not_found}
    end
  end

  # ── Sliding-window rate limit ─────────────────────────────────────────────

  defp check_rate_limit(token) do
    now = System.monotonic_time(:millisecond)
    window_start = now - @window_ms

    # Each entry is {token, timestamps_list}
    timestamps =
      case :ets.lookup(@rate_limit_table, token) do
        [{^token, ts}] -> ts
        [] -> []
      end

    # Prune timestamps outside the window
    recent = Enum.filter(timestamps, &(&1 >= window_start))

    if length(recent) >= @max_requests do
      {:error, :rate_limited}
    else
      :ets.insert(@rate_limit_table, {token, [now | recent]})
      :ok
    end
  end

  # ── Rejection helper ──────────────────────────────────────────────────────

  defp reject(conn, code, message, http_status) do
    request_id = extract_request_id(conn)

    body =
      Jason.encode!(%{
        jsonrpc: "2.0",
        error: %{code: code, message: message},
        id: request_id
      })

    conn
    |> put_resp_content_type("application/json")
    |> send_resp(http_status, body)
    |> halt()
  end

  defp extract_request_id(conn) do
    with {:ok, body, _conn} <- Plug.Conn.read_body(conn),
         {:ok, parsed} <- Jason.decode(body) do
      Map.get(parsed, "id")
    else
      _ -> nil
    end
  rescue
    _ -> nil
  end
end
