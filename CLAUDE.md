# CLAUDE.md — genieos

> This file is the primary instruction set for Claude coding agents working on
> the genieos codebase. Read it completely before writing any code. When in doubt,
> consult DESIGN.md for UI decisions and ROADMAP.md for implementation scope.
> Never rely on assumptions — check the file that owns the answer.

---

## 1. What genieos is

genieos is an infrastructure-grade control plane for AI agent fleets. It provides:

1. **The Decision Registry** — stores Architectural Decision Records (ADRs) and enforces them as runtime constraints on agent behavior.
2. **The Skill Library** — a registry of certified, versioned workflow procedures that agents execute via MCP instead of hallucinating scripts.
3. **The Rust Graph Engine** — an in-memory graph (NIF) that connects ADRs to Skills via typed governance edges, traversed synchronously on every MCP skill invocation.
4. **The MCP Server** — a JSON-RPC 2.0 HTTP endpoint that AI agents (Cursor, Devin, etc.) call to query decisions, list skills, execute skills, and propose new ADRs.
5. **The LiveView Dashboard** — a Phoenix LiveView UI for Lead Developers and DevOps Engineers to manage ADRs, Skills, Agents, and governance edges.

The primary runtime guarantee: when an agent calls `genieos/execute_skill`, the Rust graph engine traverses the governance edges for that skill and either allows execution (all preconditions met), blocks it (returns a structured error containing the governing ADR's title and rationale so the agent can self-correct), or suspends it pending human approval.

---

## 2. Technology stack

| Layer           | Technology                                                                     |
| --------------- | ------------------------------------------------------------------------------ |
| Language        | Elixir 1.16+ / OTP 26+                                                         |
| Web framework   | Phoenix 1.7+ with LiveView                                                     |
| Data layer      | Ash Framework 3.x (`ash`, `ash_postgres`, `ash_phoenix`, `ash_json_api`)       |
| Database        | PostgreSQL 16 with `pgvector` extension                                        |
| Background jobs | Oban 2.x                                                                       |
| Graph engine    | Rust NIF via `Rustler` (crate at `native/genieos_graph/`)                      |
| Embeddings      | OpenAI `text-embedding-3-small` (default) or Ollama `nomic-embed-text` (local) |
| HTTP client     | `req`                                                                          |
| Test framework  | ExUnit + `Ash.Test` for resource tests + `Phoenix.LiveViewTest` for UI         |
| Code quality    | `credo --strict`, `dialyzer`                                                   |
| Benchmarks      | `Benchee` (Elixir), `criterion` (Rust)                                         |

---

## 3. Project structure

```
genieos/
├── lib/
│   ├── genieos/
│   │   ├── decisions/
│   │   │   ├── adr.ex              # genieos.Decisions.ADR resource
│   │   │   └── decisions.ex        # genieos.Decisions domain + public API
│   │   ├── skills/
│   │   │   ├── skill.ex
│   │   │   ├── executor.ex         # genieos.Skills.Executor — elixir/shell/http dispatch
│   │   │   └── skills.ex
│   │   ├── agents/
│   │   │   ├── agent.ex
│   │   │   └── agents.ex
│   │   ├── audit/
│   │   │   ├── entry.ex
│   │   │   ├── audit.ex
│   │   │   └── log.ex              # genieos.Audit.log/1 — public logging function
│   │   ├── graph/
│   │   │   ├── graph.ex            # genieos.Graph — NIF wrapper with typed signatures
│   │   │   ├── edge.ex             # genieos.Graph.Edge — Ash resource
│   │   │   ├── notifier.ex         # genieos.Graph.Notifier — keeps NIF in sync with DB
│   │   │   ├── loader.ex           # genieos.Graph.Loader — startup population task
│   │   │   ├── supervisor.ex       # genieos.Graph.Supervisor
│   │   │   └── impact_query.ex     # genieos.Graph.ImpactQuery
│   │   ├── search/
│   │   │   └── search.ex           # genieos.Search — semantic search + conflict check
│   │   ├── embeddings/
│   │   │   ├── client.ex           # genieos.Embeddings.Client behaviour
│   │   │   ├── open_ai_client.ex
│   │   │   ├── ollama_client.ex
│   │   │   └── workers/
│   │   │       ├── embed_adr.ex
│   │   │       └── embed_skill.ex
│   │   ├── mcp/
│   │   │   ├── router.ex           # genieos.MCP.Router — JSON-RPC dispatch
│   │   │   ├── auth_plug.ex        # genieos.MCP.AuthPlug
│   │   │   ├── approval_request.ex # Ash resource
│   │   │   ├── handler.ex          # genieos.MCP.Handler behaviour
│   │   │   └── handlers/
│   │   │       ├── query_decisions.ex
│   │   │       ├── list_skills.ex
│   │   │       ├── execute_skill.ex
│   │   │       ├── propose_adr.ex
│   │   │       ├── get_approval_status.ex
│   │   │       └── resolve_approval.ex
│   │   └── telemetry.ex
│   └── genieos_web/
│       ├── live/
│       │   ├── overview_live.ex
│       │   ├── decisions_live/
│       │   │   ├── index.ex
│       │   │   ├── show.ex
│       │   │   └── new.ex
│       │   ├── skills_live/
│       │   │   ├── index.ex
│       │   │   ├── show.ex
│       │   │   ├── new.ex
│       │   │   ├── edge_modal.ex   # LiveComponent
│       │   │   └── edge_row.ex     # LiveComponent
│       │   ├── agents_live/
│       │   │   ├── index.ex
│       │   │   └── slide_over.ex   # LiveComponent
│       │   ├── audit_live/
│       │   │   └── index.ex
│       │   ├── approvals_live.ex
│       │   └── settings_live.ex
│       ├── components/
│       │   ├── badge.ex
│       │   ├── progress_bar.ex
│       │   ├── filter_pills.ex
│       │   ├── status_dot.ex
│       │   ├── tag_input.ex
│       │   ├── conflict_checker.ex
│       │   ├── conflict_bar.ex
│       │   ├── approval_bar.ex
│       │   ├── adr_preview.ex
│       │   ├── audit_table.ex
│       │   └── impact_graph.ex     # Static SVG — no JS, no xyflow
│       ├── controllers/
│       │   ├── mcp_controller.ex
│       │   └── health_controller.ex
│       └── layouts/
│           └── app.ex
├── native/
│   └── genieos_graph/               # Rust NIF crate
│       ├── Cargo.toml
│       └── src/
│           ├── lib.rs
│           ├── graph.rs
│           ├── node.rs
│           └── edge.rs
├── priv/repo/migrations/
├── test/
│   ├── genieos/                     # Unit and integration tests
│   ├── genieos_web/                 # LiveView and controller tests
│   └── smoke/                      # Smoke tests against live docker-compose stack
├── bench/                          # Benchee benchmark scripts
├── CLAUDE.md                       # This file
├── DESIGN.md                       # UI/UX design system and component spec
├── ROADMAP.md                      # v1 slices with checkable items
└── BENCHMARKS.md                   # Validated perf results for [PERF] items
```

---

## 4. Core rules — read these first

These rules are non-negotiable. Violating them will cause CI to fail or break
agent integrations.

## 7. MCP server patterns

### 7.1 JSON-RPC 2.0 envelope

All requests and responses use JSON-RPC 2.0:

```json
// Request
{
  "jsonrpc": "2.0",
  "method": "genieos/execute_skill",
  "params": { "skill_id": "SKL-003", "arguments": {}, "context": {} },
  "id": "req-123"
}

// Success response
{ "jsonrpc": "2.0", "result": { "status": "success", ... }, "id": "req-123" }

// Error response
{ "jsonrpc": "2.0", "error": { "code": -32003, "message": "Execution blocked" }, "id": "req-123" }
```

Standard error codes:

| Code     | Meaning                                              |
| -------- | ---------------------------------------------------- |
| `-32700` | Parse error (malformed JSON)                         |
| `-32600` | Invalid request (missing JSON-RPC fields)            |
| `-32601` | Method not found                                     |
| `-32602` | Invalid params (missing required method params)      |
| `-32001` | Unauthorized (missing or invalid bearer token)       |
| `-32002` | Rate limited                                         |
| `-32003` | Execution blocked by governance precondition         |
| `-32004` | Approval pending (not an error — a suspension state) |

### 7.2 Handler behaviour

```elixir
defmodule genieos.MCP.Handler do
  @callback handle(params :: map(), agent :: %genieos.Agents.Agent{}) ::
    {:ok, map()} | {:error, integer(), map() | String.t()}
end
```

### 7.3 `execute_skill` enforcement sequence — do not change the order

```
1. Verify skill exists and status == :certified
2. Verify agent role is permitted to call this skill (destructive check)
3. get_edges_for_skill(skill_id) — fetch active governance edges from NIF
4. Evaluate PRECONDITION edges synchronously:
     for each edge: check arguments[argument_name] exists and is non-null
     if validation_expr present: evaluate it
     on failure: log denied, return {:error, -32003, %{blocked_by, adr_title, adr_rationale, missing_argument, validation_rule}}
5. Evaluate APPROVAL edges synchronously:
     if context.environment matches trigger_context:
       create ApprovalRequest record
       log flagged
       return {:ok, %{status: "pending_approval", request_id, approver_roles, governed_by}}
6. Register CONSTRAINT edges as post-execution assertions in a local map
7. Collect field lists from AUDIT edges for log enrichment
8. Execute via genieos.Skills.Executor.run(skill, arguments)
9. Evaluate CONSTRAINT assertions against result
     on failure: trigger compensation log, return error
10. increment_execution(skill.id, success: true)
11. Task.start audit log with outcome :success and governed_by list
12. Return {:ok, %{status: "success", result, latency_ms, governed_by}}
```

### 7.4 Precondition block response shape — agents depend on this

This is the response an agent uses to self-correct. Do not rename these fields:

```json
{
  "jsonrpc": "2.0",
  "error": {
    "code": -32003,
    "message": "Execution blocked by governance",
    "data": {
      "blocked_by": "ADR-004",
      "adr_title": "PII encryption at rest (AES-256)",
      "adr_rationale": "All PII data must be encrypted...",
      "missing_argument": "encryption_key",
      "validation_rule": "String.length(v) == 64"
    }
  },
  "id": "req-123"
}
```

---

## 8. LiveView patterns

### 8.1 PubSub subscriptions

Every LiveView showing live data subscribes in `mount/3`:

```elixir
def mount(_params, _session, socket) do
  if connected?(socket) do
    Phoenix.PubSub.subscribe(genieos.PubSub, "adrs:changed")
    Phoenix.PubSub.subscribe(genieos.PubSub, "agents:changed")
    Phoenix.PubSub.subscribe(genieos.PubSub, "audit:new")
    Phoenix.PubSub.subscribe(genieos.PubSub, "approvals:new")
  end
  {:ok, assign(socket, load_initial_assigns())}
end

def handle_info({:adr_accepted, _adr}, socket) do
  {:noreply, assign(socket, adrs: genieos.Decisions.list_adrs!())}
end
```

### 8.2 Filters stay in assigns — never query on every filter click

```elixir
# On mount: load all ADRs once
socket = assign(socket, all_adrs: genieos.Decisions.list_adrs!(), active_filter: "all")

# On filter click: filter in-memory
def handle_event("filter", %{"status" => status}, socket) do
  filtered = filter_by_status(socket.assigns.all_adrs, status)
  {:noreply, assign(socket, filtered_adrs: filtered, active_filter: status)}
end

defp filter_by_status(adrs, "all"), do: adrs
defp filter_by_status(adrs, s), do: Enum.filter(adrs, &(to_string(&1.status) == s))
```

### 8.3 Async conflict checking with debounce

Use `phx-debounce="500"` on the form input. Handle the change event by starting
a Task and receiving the result as a `handle_info`:

```elixir
def handle_event("validate", %{"adr" => params}, socket) do
  pid = self()
  Task.start(fn ->
    conflicts = genieos.Search.conflict_check(%{
      title: params["title"],
      decision_statement: params["decision_statement"]
    })
    send(pid, {:conflict_result, conflicts})
  end)
  {:noreply, assign(socket, form_params: params)}
end

def handle_info({:conflict_result, conflicts}, socket) do
  {:noreply, assign(socket, conflicts: conflicts)}
end
```

### 8.4 LiveView stream for large audit log

```elixir
def mount(_params, _session, socket) do
  entries = genieos.Audit.list_recent(limit: 50)
  {:ok, stream(socket, :audit_entries, entries)}
end

# In .heex template:
# <div id="audit-entries" phx-update="stream">
#   <div :for={{dom_id, entry} <- @streams.audit_entries} id={dom_id}>
```

### 8.5 Component conventions

Reusable elements are function components in `genieosWeb.Components.*`. They accept
assigns, emit events, and have no side effects. Use `Phoenix.LiveComponent` (stateful)
only for `EdgeModal`, `SlideOver`, and `EdgeRow` — elements that manage their own
open/closed or step state.

```elixir
# Function component — stateless
defmodule genieosWeb.Components.Badge do
  use Phoenix.Component

  attr :status, :atom, required: true

  def badge(assigns) do
    ~H"""
    <span class={["badge", badge_class(@status)]}>
      <%= humanize(@status) %>
    </span>
    """
  end

  defp badge_class(:accepted), do: "badge-accepted"
  defp badge_class(:proposed), do: "badge-proposed"
  defp badge_class(:deprecated), do: "badge-deprecated"
  defp badge_class(:certified), do: "badge-certified"
  defp badge_class(:destructive), do: "badge-destructive"
  defp badge_class(_), do: "badge-default"
end
```

### 8.6 Step form navigation

Multi-step forms (New ADR, New Skill) use `socket.assigns.step` (integer 1–4).
Validate required fields for the current step before allowing `Continue`:

```elixir
def handle_event("continue", _params, %{assigns: %{step: step}} = socket) do
  case validate_step(step, socket.assigns.form_params) do
    :ok ->
      {:noreply, assign(socket, step: step + 1)}
    {:error, errors} ->
      {:noreply, assign(socket, step_errors: errors)}
  end
end

def handle_event("back", _params, %{assigns: %{step: step}} = socket) do
  {:noreply, assign(socket, step: max(1, step - 1))}
end
```

---

## 9. Testing patterns

### 9.1 Test structure

```
test/
├── genieos/
│   ├── decisions/adr_test.exs
│   ├── skills/skill_test.exs
│   ├── graph/graph_test.exs          # NIF integration — async: false
│   ├── search/search_test.exs
│   └── mcp/execute_skill_test.exs   # MCP handler integration — async: false
├── genieos_web/
│   ├── live/overview_live_test.exs
│   ├── live/decisions_live_test.exs
│   └── controllers/mcp_controller_test.exs
└── smoke/                            # Run with --only smoke tag
    ├── smoke_mcp_query_test.exs
    ├── smoke_mcp_execute_test.exs
    ├── smoke_mcp_propose_test.exs
    └── smoke_approval_test.exs
```

### 9.2 Ash resource tests

```elixir
defmodule genieos.Decisions.ADRTest do
  use genieos.DataCase, async: true
  import genieos.Test.Factories

  setup do
    {:ok,
     senior: %genieos.Agents.Agent{id: "agent-1", role: :senior_architect},
     junior: %genieos.Agents.Agent{id: "agent-2", role: :junior_patcher}}
  end

  test "senior-architect can accept a proposed ADR", %{senior: actor} do
    {:ok, adr} = genieos.Decisions.create_adr(valid_adr_attrs(), actor: actor)
    assert {:ok, accepted} = genieos.Decisions.accept_adr(adr, actor: actor)
    assert accepted.status == :accepted
  end

  test "junior-patcher cannot accept an ADR", %{junior: actor} do
    {:ok, adr} = genieos.Decisions.create_adr(valid_adr_attrs(), actor: actor)
    assert {:error, %Ash.Error.Forbidden{}} = genieos.Decisions.accept_adr(adr, actor: actor)
  end

  test "locked ADR rejects update", %{senior: actor} do
    {:ok, adr} = genieos.Decisions.create_adr(
      Map.put(valid_adr_attrs(), :locked, true), actor: actor, authorize?: false
    )
    assert {:error, %Ash.Error.Forbidden{}} =
      genieos.Decisions.update_adr(adr, %{title: "Changed"}, actor: actor)
  end
end
```

### 9.3 NIF tests must use `async: false`

The NIF holds global state. NIF tests must not run concurrently:

```elixir
defmodule genieos.GraphTest do
  use genieos.DataCase, async: false  # Required — NIF is a global singleton

  setup do
    # Clean the graph before each test
    genieos.Graph.Native.reset_graph()
    :ok
  end

  test "get_edges_for_skill returns enforcement_active edges only" do
    genieos.Graph.Native.add_node("ADR-001", "decision", "Use Ash")
    genieos.Graph.Native.add_node("SKL-001", "skill", "run_migrations")
    genieos.Graph.Native.add_edge(%{
      "id" => "edge-1",
      "source_id" => "ADR-001",
      "target_id" => "SKL-001",
      "edge_type" => "precondition",
      "enforcement_active" => true,
      "metadata" => Jason.encode!(%{argument_name: "ash_context"})
    })

    {:ok, edges} = genieos.Graph.get_edges_for_skill("SKL-001")
    assert length(edges) == 1
    assert hd(edges).source_id == "ADR-001"
  end
end
```

### 9.4 MCP handler integration tests

```elixir
defmodule genieos.MCP.ExecuteSkillTest do
  use genieos.DataCase, async: false
  import genieos.Test.Factories

  setup do
    agent = seed_agent!(role: :junior_patcher)
    skill = seed_certified_skill!("deploy_production", risk: :destructive)
    adr = seed_accepted_adr!("PII Encryption", locked: true)
    _edge = seed_precondition_edge!(adr, skill, argument_name: "encryption_key",
                                    validation_expr: "String.length(v) == 64")
    {:ok, agent: agent, skill: skill, adr: adr}
  end

  test "blocks when required argument missing", %{agent: agent, skill: skill, adr: adr} do
    assert {:error, -32003, reason} =
      genieos.MCP.Handlers.ExecuteSkill.handle(
        %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
        agent
      )

    assert reason.blocked_by == adr.id
    assert reason.missing_argument == "encryption_key"
    assert is_binary(reason.adr_title)
    assert is_binary(reason.adr_rationale)
  end

  test "allows execution with valid argument", %{agent: agent, skill: skill} do
    assert {:ok, %{status: "success"}} =
      genieos.MCP.Handlers.ExecuteSkill.handle(
        %{
          "skill_id" => skill.id,
          "arguments" => %{"encryption_key" => String.duplicate("a", 64)},
          "context" => %{}
        },
        agent
      )
  end

  test "creates audit entry on successful execution", %{agent: agent, skill: skill} do
    genieos.MCP.Handlers.ExecuteSkill.handle(
      %{"skill_id" => skill.id,
        "arguments" => %{"encryption_key" => String.duplicate("a", 64)},
        "context" => %{}},
      agent
    )

    # Wait for async audit write
    Process.sleep(50)

    entries = genieos.Audit.list_for_agent!(agent.id, authorize?: false)
    assert Enum.any?(entries, &(&1.outcome == :success and &1.target_id == skill.id))
  end
end
```

### 9.5 LiveView tests

```elixir
defmodule genieosWeb.DecisionsLiveTest do
  use genieosWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import genieos.Test.Factories

  setup :register_and_log_in_user

  test "renders decision list", %{conn: conn} do
    seed_accepted_adr!("Use Ash for all data access")

    {:ok, _view, html} = live(conn, "/decisions")
    assert html =~ "Use Ash for all data access"
    assert html =~ "ADR-"
  end

  test "filter pills narrow the list", %{conn: conn} do
    seed_accepted_adr!("Accepted ADR")
    seed_proposed_adr!("Proposed ADR")

    {:ok, view, _html} = live(conn, "/decisions")

    html = view |> element("[phx-click='filter'][phx-value-status='accepted']") |> render_click()
    assert html =~ "Accepted ADR"
    refute html =~ "Proposed ADR"
  end

  test "conflict checker fires on input", %{conn: conn} do
    seed_locked_adr!("Use Ash for all data access")

    {:ok, view, _html} = live(conn, "/decisions/new")

    # Simulate debounced input change + async conflict result
    render_change(view, "validate", %{"adr" => %{"title" => "Use Ash framework"}})
    send(view.pid, {:conflict_result, [%{adr_id: "ADR-001", similarity_score: 0.94, adr_title: "Use Ash for all data access"}]})

    assert render(view) =~ "Potential conflict"
    assert render(view) =~ "ADR-001"
  end
end
```

### 9.6 Test factory module

Keep factories in `test/support/factories.ex`. Use simple functions, not a factory library:

```elixir
defmodule genieos.Test.Factories do
  @senior %genieos.Agents.Agent{id: "factory-agent", role: :senior_architect}

  def seed_accepted_adr!(title, opts \\ []) do
    {:ok, adr} = genieos.Decisions.create_adr(%{
      title: title,
      decision_statement: "We will #{title}.",
      rationale: "Because it is the right approach.",
      author: "test-factory",
      locked: Keyword.get(opts, :locked, false)
    }, authorize?: false)

    {:ok, accepted} = genieos.Decisions.accept_adr(adr, actor: @senior)
    genieos.Decisions.get_adr!(accepted.id, authorize?: false)
  end

  def seed_certified_skill!(name, opts \\ []) do
    {:ok, skill} = genieos.Skills.create_skill(%{
      name: name,
      description: "Test skill: #{name}",
      version: "v1.0",
      risk: Keyword.get(opts, :risk, :safe),
      execution_type: :elixir,
      input_schema: %{"type" => "object", "properties" => %{}},
      execution_body: ":ok"
    }, authorize?: false)

    {:ok, certified} = genieos.Skills.certify_skill(skill, actor: @senior)
    certified
  end

  def seed_precondition_edge!(adr, skill, opts \\ []) do
    {:ok, edge} = genieos.Graph.create_edge(%{
      source_id: adr.id,
      target_id: skill.id,
      edge_type: :precondition,
      enforcement_active: true,
      metadata: %{
        argument_name: Keyword.fetch!(opts, :argument_name),
        argument_type: Keyword.get(opts, :argument_type, "string"),
        validation_expr: Keyword.get(opts, :validation_expr)
      }
    }, authorize?: false)

    edge
  end
end
```

---

## 10. Environment variables

All secrets and configuration come from environment variables. No secrets in code.

| Variable                   | Required    | Default                  | Purpose                                     |
| -------------------------- | ----------- | ------------------------ | ------------------------------------------- |
| `DATABASE_URL`             | Yes         | —                        | PostgreSQL connection string                |
| `SECRET_KEY_BASE`          | Yes         | —                        | Phoenix secret key (64+ chars)              |
| `OPENAI_API_KEY`           | Conditional | —                        | Required unless `EMBEDDING_PROVIDER=ollama` |
| `EMBEDDING_PROVIDER`       | No          | `openai`                 | `openai` or `ollama`                        |
| `OLLAMA_BASE_URL`          | No          | `http://localhost:11434` | Ollama server URL                           |
| `OLLAMA_MODEL`             | No          | `nomic-embed-text`       | Ollama embedding model                      |
| `MCP_RATE_LIMIT`           | No          | `100`                    | Max MCP requests/minute per agent token     |
| `APPROVAL_TIMEOUT_MINUTES` | No          | `10`                     | Minutes before pending approval times out   |
| `OBAN_WEB_USERNAME`        | Yes         | —                        | Basic auth username for `/oban`             |
| `OBAN_WEB_PASSWORD`        | Yes         | —                        | Basic auth password for `/oban`             |
| `PHX_HOST`                 | Yes         | —                        | Public hostname for Phoenix endpoint        |
| `PORT`                     | No          | `4000`                   | HTTP listen port                            |

---

## 11. Common commands

```bash
# Setup
mix deps.get
mix ecto.setup                         # create DB, migrate, seed

# Dev server
mix phx.server                         # localhost:4000
iex -S mix phx.server                  # with IEx shell

# Database
mix ecto.migrate
mix ecto.rollback
mix ash_postgres.generate_migrations   # after changing Ash resource schemas
                                       # always run this after schema changes

# Tests
mix test                               # full suite
mix test test/genieos/decisions/        # specific directory
mix test --only smoke                  # smoke tests (requires docker-compose stack)
mix test --failed                      # re-run only last failures
mix test --stale                       # only tests affected by changed files

# Code quality (all three must pass before marking any task complete)
mix credo --strict
mix dialyzer                           # slow first run — PLT is cached in CI
mix format --check-formatted

# Rust
cd native/genieos_graph
cargo test                             # Rust unit tests
cargo bench                            # criterion benchmarks

# Elixir benchmarks
mix run bench/semantic_search.exs

# Mix tasks
mix genieos.seed                        # insert fixture ADRs, Skills, and edges
mix genieos.export > backup.json        # export all data as JSON
mix genieos.import backup.json          # import from JSON (skips duplicates)
mix genieos.gen.mcp_config              # print Cursor/VSCode MCP config snippet


```

---

## 12. Checklist before marking a task done

Run every item in this list before checking off a ROADMAP.md item:

- [ ] `mix test` passes — zero failures, coverage ≥ 80% on touched modules (`mix coveralls`)
- [ ] `mix credo --strict` — zero new issues
- [ ] `mix format --check-formatted` — passes
- [ ] `mix dialyzer` — zero new warnings
- [ ] If an Ash resource schema was changed: `mix ash_postgres.generate_migrations` produces no new migration (all changes are captured and the migration has been run)
- [ ] If the NIF was changed: `cargo test -p genieos_graph` passes
- [ ] If the item is `[PERF]`: benchmark was run, result documented in `BENCHMARKS.md` with the date and corpus size
- [ ] If the item is `[AGENT-FACING]`: MCP method reference table in `README.md` is updated
- [ ] If the item is `[BLOCKING]`: the full test suite was run (not just the module under test)

---

## 13. Things you must never do

- **Never write raw `Ecto.Repo` calls for application data.** Use Ash. Only exception: the pgvector `fragment/1` query in `genieos.Search`.
- **Never call `authorize?: false` in application code.** Only in the graph loader, audit logger, seeds, and test factories.
- **Never hard-delete an ADR or Skill.** Soft-delete only (set status to `:deprecated` or `:rejected`).
- **Never call `genieos.Audit.log/1` outside of `Task.start/1`.** An audit failure must never crash the caller.
- **Never call the Rust NIF from inside an Ecto transaction.** NIFs cannot be rolled back.
- **Never call NIF functions directly.** Always go through `genieos.Graph`.
- **Never change a `[AGENT-FACING]` MCP response field name or type.** Add new optional fields instead.
- **Never start work on a V2 feature.** See the "Explicitly out of scope" section in ROADMAP.md. If a V2 feature seems necessary, redesign the V1 feature instead.
- **Never store canvas layout data in `graph_edges`.** That belongs in `canvas_layouts` (V2 concern — ignore entirely in V1).
- **Never use `Code.eval_string/2` outside `genieos.Skills.Executor`.** Skill certification is the only security gate for Elixir execution.
- **Never run NIF tests with `async: true`.** The NIF is a global singleton; concurrent NIF tests corrupt each other's state.
- **Never add a new MCP method without updating `README.md`.** The method reference table is the agent's API contract.

---

## 14. Document index

| Document                                          | Owns                                                                               | Consult when                                                       |
| ------------------------------------------------- | ---------------------------------------------------------------------------------- | ------------------------------------------------------------------ |
| `CLAUDE.md`                                       | Agent operating instructions, code patterns, rules                                 | Always — read first                                                |
| `references/docs/DESIGN.md`                       | UI/UX tokens, component specs, page inventory, data models, governance canvas spec | Before touching LiveView, components, or CSS                       |
| `references/docs/ROADMAP.md`                      | v1 implementation slices, scope boundaries, blocking items, perf targets           | Before starting any task; to understand what is and isn't in scope |
| `BENCHMARKS.md`                                   | Validated latency results for all `[PERF]` items                                   | Before marking a `[PERF]` item complete                            |
| `CHANGELOG.md`                                    | Version history                                                                    | When shipping a feature or fixing a breaking change                |
| `README.md`                                       | MCP method reference, quickstart guide, env vars                                   | When adding an MCP method or changing public-facing behavior       |
| `references/mockups/genieos_dashboard_light.html` | Application front end look and feel                                                | When creating phoenix live view and frontend screens               |
| `references/mockups/genieos-new_adr.html`         | Application front end look and feel                                                | When creating phoenix live view and frontend screens               |
| `references/mockups/genieos-landing.html`         | Application front end look and feel                                                | When creating phoenix live view and frontend screens               |

<!-- usage-rules-start -->
<!-- usage_rules-start -->

## usage_rules usage

_A config-driven dev tool for Elixir projects to manage AGENTS.md files and agent skills from dependencies_

## Using Usage Rules

Many packages have usage rules, which you should _thoroughly_ consult before taking any
action. These usage rules contain guidelines and rules _directly from the package authors_.
They are your best source of knowledge for making decisions.

## Modules & functions in the current app and dependencies

When looking for docs for modules & functions that are dependencies of the current project,
or for Elixir itself, use `mix usage_rules.docs`

```
# Search a whole module
mix usage_rules.docs Enum

# Search a specific function
mix usage_rules.docs Enum.zip

# Search a specific function & arity
mix usage_rules.docs Enum.zip/1
```

## Searching Documentation

You should also consult the documentation of any tools you are using, early and often. The best
way to accomplish this is to use the `usage_rules.search_docs` mix task. Once you have
found what you are looking for, use the links in the search results to get more detail. For example:

```
# Search docs for all packages in the current application, including Elixir
mix usage_rules.search_docs Enum.zip

# Search docs for specific packages
mix usage_rules.search_docs Req.get -p req

# Search docs for multi-word queries
mix usage_rules.search_docs "making requests" -p req

# Search only in titles (useful for finding specific functions/modules)
mix usage_rules.search_docs "Enum.zip" --query-by title
```

<!-- usage_rules-end -->
<!-- usage_rules:elixir-start -->

## usage_rules:elixir usage

# Elixir Core Usage Rules

## Pattern Matching

- Use pattern matching over conditional logic when possible
- Prefer to match on function heads instead of using `if`/`else` or `case` in function bodies
- `%{}` matches ANY map, not just empty maps. Use `map_size(map) == 0` guard to check for truly empty maps

## Error Handling

- Use `{:ok, result}` and `{:error, reason}` tuples for operations that can fail
- Avoid raising exceptions for control flow
- Use `with` for chaining operations that return `{:ok, _}` or `{:error, _}`

## Common Mistakes to Avoid

- Elixir has no `return` statement, nor early returns. The last expression in a block is always returned.
- Don't use `Enum` functions on large collections when `Stream` is more appropriate
- Avoid nested `case` statements - refactor to a single `case`, `with` or separate functions
- Don't use `String.to_atom/1` on user input (memory leak risk)
- Lists and enumerables cannot be indexed with brackets. Use pattern matching or `Enum` functions
- Prefer `Enum` functions like `Enum.reduce` over recursion
- When recursion is necessary, prefer to use pattern matching in function heads for base case detection
- Using the process dictionary is typically a sign of unidiomatic code
- Only use macros if explicitly requested
- There are many useful standard library functions, prefer to use them where possible

## Function Design

- Use guard clauses: `when is_binary(name) and byte_size(name) > 0`
- Prefer multiple function clauses over complex conditional logic
- Name functions descriptively: `calculate_total_price/2` not `calc/2`
- Predicate function names should not start with `is` and should end in a question mark.
- Names like `is_thing` should be reserved for guards

## Data Structures

- Use structs over maps when the shape is known: `defstruct [:name, :age]`
- Prefer keyword lists for options: `[timeout: 5000, retries: 3]`
- Use maps for dynamic key-value data
- Prefer to prepend to lists `[new | list]` not `list ++ [new]`

## Mix Tasks

- Use `mix help` to list available mix tasks
- Use `mix help task_name` to get docs for an individual task
- Read the docs and options fully before using tasks

## Testing

- Run tests in a specific file with `mix test test/my_test.exs` and a specific test with the line number `mix test path/to/test.exs:123`
- Limit the number of failed tests with `mix test --max-failures n`
- Use `@tag` to tag specific tests, and `mix test --only tag` to run only those tests
- Use `assert_raise` for testing expected exceptions: `assert_raise ArgumentError, fn -> invalid_function() end`
- Use `mix help test` to for full documentation on running tests

## Debugging

- Use `dbg/1` to print values while debugging. This will display the formatted value and other relevant information in the console.

<!-- usage_rules:elixir-end -->
<!-- usage_rules:otp-start -->

## usage_rules:otp usage

# OTP Usage Rules

## GenServer Best Practices

- Keep state simple and serializable
- Handle all expected messages explicitly
- Use `handle_continue/2` for post-init work
- Implement proper cleanup in `terminate/2` when necessary

## Process Communication

- Use `GenServer.call/3` for synchronous requests expecting replies
- Use `GenServer.cast/2` for fire-and-forget messages.
- When in doubt, use `call` over `cast`, to ensure back-pressure
- Set appropriate timeouts for `call/3` operations

## Fault Tolerance

- Set up processes such that they can handle crashing and being restarted by supervisors
- Use `:max_restarts` and `:max_seconds` to prevent restart loops

## Task and Async

- Use `Task.Supervisor` for better fault tolerance
- Handle task failures with `Task.yield/2` or `Task.shutdown/2`
- Set appropriate task timeouts
- Use `Task.async_stream/3` for concurrent enumeration with back-pressure

<!-- usage_rules:otp-end -->
<!-- usage-rules-end -->
