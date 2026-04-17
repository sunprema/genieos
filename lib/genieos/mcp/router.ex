defmodule Genieos.MCP.Router do
  @moduledoc """
  Dispatches JSON-RPC 2.0 method calls to the appropriate handler module.
  Supports both the standard MCP protocol (initialize / tools/list / tools/call)
  and the legacy genieos/* method names.
  """

  @handlers %{
    "genieos/query_decisions" => Genieos.MCP.Handlers.QueryDecisions,
    "genieos/list_skills" => Genieos.MCP.Handlers.ListSkills,
    "genieos/execute_skill" => Genieos.MCP.Handlers.ExecuteSkill,
    "genieos/propose_adr" => Genieos.MCP.Handlers.ProposeAdr,
    "genieos/get_approval_status" => Genieos.MCP.Handlers.GetApprovalStatus,
    "genieos/resolve_approval" => Genieos.MCP.Handlers.ResolveApproval,
    "genieos/get_context" => Genieos.MCP.Handlers.GetContext
  }

  # Standard MCP tool definitions exposed via tools/list
  @tools [
    %{
      name: "genieos_query_decisions",
      description:
        "Search and retrieve Architectural Decision Records (ADRs) from the genieos Decision Registry.",
      inputSchema: %{
        type: "object",
        properties: %{
          query: %{type: "string", description: "Semantic search query"},
          status: %{
            type: "string",
            enum: ["proposed", "accepted", "deprecated", "superseded"],
            description: "Filter by status"
          },
          module: %{type: "string", description: "Filter by module/area"},
          limit: %{type: "integer", default: 10, description: "Max results to return"}
        }
      }
    },
    %{
      name: "genieos_list_skills",
      description: "List certified skills available for execution via the genieos Skill Library.",
      inputSchema: %{
        type: "object",
        properties: %{
          risk: %{
            type: "string",
            enum: ["safe", "destructive"],
            description: "Filter by risk level"
          },
          execution_type: %{
            type: "string",
            enum: ["elixir", "shell", "http"],
            description: "Filter by execution type"
          }
        }
      }
    },
    %{
      name: "genieos_execute_skill",
      description:
        "Execute a certified skill. The governance engine will check preconditions, approvals, and constraints before running.",
      inputSchema: %{
        type: "object",
        required: ["skill_id", "arguments"],
        properties: %{
          skill_id: %{type: "string", description: "UUID of the certified skill to execute"},
          arguments: %{
            type: "object",
            description: "Input arguments matching the skill's input_schema"
          },
          context: %{
            type: "object",
            description: "Execution context (environment, etc.)",
            default: %{}
          }
        }
      }
    },
    %{
      name: "genieos_propose_adr",
      description: "Propose a new Architectural Decision Record for human review.",
      inputSchema: %{
        type: "object",
        required: ["title", "decision_statement", "rationale", "author"],
        properties: %{
          title: %{type: "string"},
          decision_statement: %{type: "string"},
          rationale: %{type: "string"},
          author: %{type: "string"},
          module: %{type: "string"},
          alternatives_considered: %{type: "string"},
          tags: %{type: "array", items: %{type: "string"}}
        }
      }
    },
    %{
      name: "genieos_get_approval_status",
      description: "Check the status of a pending approval request.",
      inputSchema: %{
        type: "object",
        required: ["request_id"],
        properties: %{
          request_id: %{type: "string", description: "UUID of the approval request"}
        }
      }
    },
    %{
      name: "genieos_resolve_approval",
      description: "Approve or reject a pending approval request (devops role required).",
      inputSchema: %{
        type: "object",
        required: ["request_id", "decision"],
        properties: %{
          request_id: %{type: "string"},
          decision: %{type: "string", enum: ["approved", "rejected"]},
          reason: %{type: "string"}
        }
      }
    },
    %{
      name: "genieos_get_context",
      description:
        "Retrieve a context skill document (runbook, convention guide, compliance doc) by id or name slug. Read this before executing skills that require it via governance preconditions.",
      inputSchema: %{
        type: "object",
        required: ["topic"],
        properties: %{
          topic: %{
            type: "string",
            description: "Context skill UUID or snake_case name slug"
          }
        }
      }
    }
  ]

  # Tool name → genieos method name mapping
  @tool_to_method %{
    "genieos_query_decisions" => "genieos/query_decisions",
    "genieos_list_skills" => "genieos/list_skills",
    "genieos_execute_skill" => "genieos/execute_skill",
    "genieos_propose_adr" => "genieos/propose_adr",
    "genieos_get_approval_status" => "genieos/get_approval_status",
    "genieos_resolve_approval" => "genieos/resolve_approval",
    "genieos_get_context" => "genieos/get_context"
  }

  def dispatch(%{"method" => method, "params" => params}, agent) do
    case method do
      "initialize" ->
        {:ok,
         %{
           protocolVersion: "2024-11-05",
           capabilities: %{tools: %{}},
           serverInfo: %{name: "genieos", version: "1.0.0"}
         }}

      "notifications/initialized" ->
        {:ok, %{}}

      "tools/list" ->
        {:ok, %{tools: @tools}}

      "tools/call" ->
        tool_name = params["name"]
        tool_args = params["arguments"] || %{}

        case Map.get(@tool_to_method, tool_name) do
          nil ->
            {:error, -32_601, "Unknown tool: #{tool_name}"}

          genieos_method ->
            handler = Map.fetch!(@handlers, genieos_method)

            dispatch_with_telemetry(genieos_method, handler, tool_args, agent, fn
              {:ok, result} ->
                {:ok, %{content: [%{type: "text", text: Jason.encode!(result, pretty: true)}]}}

              {:error, _code, data} when is_binary(data) ->
                {:ok, %{content: [%{type: "text", text: data}], isError: true}}

              {:error, _code, data} when is_map(data) ->
                {:ok,
                 %{
                   content: [%{type: "text", text: Jason.encode!(data, pretty: true)}],
                   isError: true
                 }}
            end)
        end

      _ ->
        case Map.get(@handlers, method) do
          nil ->
            {:error, -32_601, "Method not found: #{method}"}

          handler ->
            dispatch_with_telemetry(method, handler, params || %{}, agent, &Function.identity/1)
        end
    end
  end

  def dispatch(%{"method" => _method} = request, agent) do
    dispatch(Map.put_new(request, "params", %{}), agent)
  end

  def dispatch(_request, _agent) do
    {:error, -32_600, "Invalid request — missing method field"}
  end

  defp dispatch_with_telemetry(method, handler, params, agent, transform) do
    start = System.monotonic_time(:microsecond)
    result = handler.handle(params, agent)
    latency_ms = div(System.monotonic_time(:microsecond) - start, 1000)

    outcome =
      case result do
        {:ok, _} -> :success
        {:error, _, _} -> :error
      end

    :telemetry.execute(
      [:genieos, :mcp, :request, :stop],
      %{latency_ms: latency_ms},
      %{method: method, outcome: outcome}
    )

    transform.(result)
  end
end
