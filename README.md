# Genieos

To start your Phoenix server:

* Run `mix setup` to install and setup dependencies
* Start Phoenix endpoint with `mix phx.server` or inside IEx with `iex -S mix phx.server`

Now you can visit [`localhost:4000`](http://localhost:4000) from your browser.

Ready to run in production? Please [check our deployment guides](https://hexdocs.pm/phoenix/deployment.html).

## MCP Method Reference

All MCP methods use JSON-RPC 2.0 over `POST /api/mcp`. Bearer token required.

| Method | Tool name (MCP standard) | Description |
|---|---|---|
| `genieos/query_decisions` | `genieos_query_decisions` | Search ADRs by semantic query, status, or module |
| `genieos/list_skills` | `genieos_list_skills` | List certified skills; filter by `risk` or `execution_type`. Returns `skill_type` and `guidance` fields. |
| `genieos/execute_skill` | `genieos_execute_skill` | Execute a certified skill. Governance engine enforces preconditions, approval gates, and constraints. |
| `genieos/propose_adr` | `genieos_propose_adr` | Submit a new Architectural Decision Record for human review |
| `genieos/get_approval_status` | `genieos_get_approval_status` | Poll the status of a pending approval request |
| `genieos/resolve_approval` | `genieos_resolve_approval` | Approve or reject a pending approval (devops role required) |
| `genieos/get_context` | `genieos_get_context` | Retrieve a context skill document (runbook, convention guide, compliance doc) by id or name slug. Read this before executing skills that require it via governance preconditions. |

### `genieos/get_context` params

| Field | Type | Required | Description |
|---|---|---|---|
| `topic` | string | yes | Context skill UUID or snake_case name slug |

### Response

```json
{
  "id": "uuid",
  "name": "pii_handling_guide",
  "description": "...",
  "guidance_markdown": "## Rules\n\n...",
  "guidance_html": "<h2>Rules</h2>..."
}
```

### Context skill precondition

When a governance edge has `context_skill_id` in its metadata, `genieos/execute_skill`
will block with `-32003` unless `context.fetched_context` contains that skill's id.
Agents must call `genieos/get_context` first, then pass the id back:

```json
{
  "skill_id": "...",
  "arguments": {},
  "context": { "fetched_context": ["<context-skill-id>"] }
}
```

## Learn more

* Official website: https://www.phoenixframework.org/
* Guides: https://hexdocs.pm/phoenix/overview.html
* Docs: https://hexdocs.pm/phoenix
* Forum: https://elixirforum.com/c/phoenix-forum
* Source: https://github.com/phoenixframework/phoenix
