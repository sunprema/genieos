defmodule Genieos.MCP.Handler do
  @moduledoc """
  Behaviour for MCP method handlers.

  Each handler receives the validated `params` map from the JSON-RPC request
  and the authenticated `agent` struct, and returns either a success map or
  a tuple with an error code and data.
  """

  @callback handle(params :: map(), agent :: %Genieos.Agents.Agent{}) ::
              {:ok, map()} | {:error, integer(), map() | String.t()}
end
