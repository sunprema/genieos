# ROADMAP.md — genieos v1

> **Scope:** Version 1 only. The Governance Canvas (LiveSvelte + xyflow) is explicitly
> out of scope — see DESIGN.md §9 and the V2 rationale in the product notes. Every
> slice below is independently deployable and testable. Work through slices in order;
> later slices depend on earlier ones.
>
> **Conventions:**
>
> - Each item is a discrete, verifiable unit of work.
> - `[BLOCKING]` items must be complete before the next slice begins.
> - `[AGENT-FACING]` items affect the MCP API surface — breaking changes here break agent integrations.
> - `[PERF]` items have latency targets that must be validated before marking complete.

---

## Slice 0 — Project skeleton

> Goal: a running Phoenix app with the correct dependency tree, folder structure,
> and CI pipeline. Nothing works end-to-end yet. Everything compiles.

- [x] `mix phx.new genieos --no-html --no-assets --database postgres` then re-add LiveView and assets with correct config
- [x] Add dependencies to `mix.exs`: `ash`, `ash_postgres`, `ash_phoenix`, `ash_json_api`, `oban`, `rustler`, `pgvector` (Elixir wrapper), `req` (HTTP client)
- [x] Configure `AshPostgres.Repo` with pgvector extension enabled (`CREATE EXTENSION IF NOT EXISTS vector`)
- [x] Configure `Oban` with a `default` queue (concurrency 10) and an `embeddings` queue (concurrency 3)
- [x] Set up `Rustler` crate skeleton at `native/genieos_graph/` — empty NIF that exports one no-op function `ping/0` returning `:ok`
- [x] Confirm `mix compile` succeeds with zero warnings
- [x] Add `.env.example` with all required environment variables documented

---

## Slice 1 — Ash resources: Decision Registry

> Goal: ADRs can be created, read, updated, and queried via the Ash API.
> No embeddings yet. No UI yet.

- [x] Define `genieos.Decisions.ADR` Ash resource with attributes:
  - `id` (uuid, primary key)
  - `title` (string, required)
  - `status` (atom enum: `proposed | accepted | deprecated | superseded`, default `proposed`)
  - `locked` (boolean, default `false`)
  - `module` (string, optional)
  - `tags` (array of string, default `[]`)
  - `decision_statement` (string, required)
  - `rationale` (string, required)
  - `alternatives_considered` (string, optional)
  - `positive_consequences` (string, optional)
  - `negative_consequences` (string, optional)
  - `links` (array of string, default `[]`)
  - `superseded_by` (uuid, optional, belongs_to self)
  - `author` (string, required)
  - `inserted_at`, `updated_at`
- [x] Define `genieos.Decisions` domain
- [x] Implement actions: `create`, `read`, `update`, `list`, `get_by_id`
- [x] Implement `destroy` as soft-delete only — sets `status` to `deprecated`, never hard deletes
- [x] Implement custom action `accept` — transitions `proposed → accepted`, enforces role check (`senior-architect` or `devops` only), calls `genieos.Graph.set_enforcement_active(adr_id, true)` (no-op until Slice 5, stub it)
- [x] Implement custom action `supersede` — requires `superseded_by` UUID argument, transitions to `superseded`
- [x] Add Ash Policy: `locked: true` ADRs reject `update` and `destroy` unless caller passes `override: true` — raise `Ash.Error.Forbidden`
- [x] Add Ash Policy: only `senior-architect` and `devops` roles can call `accept`
- [x] Write `mix ash_postgres.generate_migrations` and confirm migration runs cleanly
- [x] Write unit tests for all actions and all policy branches using `Ash.Test`
- [x] `[BLOCKING]` All tests pass; `mix ecto.migrate` runs without errors

---

## Slice 2 — Ash resources: Skill Library

> Goal: Skills can be created, versioned, certified, and queried.
> No execution yet. No embeddings yet.

- [x] Define `genieos.Skills.Skill` Ash resource with attributes:
  - `id` (uuid)
  - `name` (string, required — validate snake_case format with a regex constraint)
  - `description` (string, required)
  - `version` (string, required — validate semver format)
  - `status` (atom enum: `pending | review | certified | rejected`, default `pending`)
  - `risk` (atom enum: `safe | destructive`, required)
  - `execution_type` (atom enum: `elixir | shell | http`, required)
  - `input_schema` (map — JSON Schema object, required)
  - `execution_body` (string, required)
  - `timeout_ms` (integer, default 30_000)
  - `executions` (integer, default 0)
  - `success_count` (integer, default 0)
  - `inserted_at`, `updated_at`
- [x] Add calculated attribute `success_rate` — `success_count / max(executions, 1) * 100`
- [x] Define `genieos.Skills` domain
- [x] Implement actions: `create`, `read`, `update`, `list`, `get_by_id`
- [x] Implement custom action `certify` — transitions to `certified`, role-gated to `senior-architect` / `devops`
- [x] Implement custom action `reject` — requires `rejection_reason` string argument, transitions to `rejected`
- [x] Implement custom action `increment_execution` — atomically increments `executions` and optionally `success_count`; called by the execution layer in Slice 6
- [x] Add Ash Policy: `destructive` skills cannot be executed by `junior-patcher` role (enforced in Slice 6 execution layer, policy defined here)
- [x] Add Ash Policy: only `senior-architect` and `devops` can call `certify`
- [x] Write migrations; write unit tests for all actions and policies
- [x] `[BLOCKING]` All tests pass

---

## Slice 3 — Ash resources: Agent Registry and Audit Log

> Goal: agents can be registered and given roles; all governed actions produce
> structured audit log entries.

- [x] Define `genieos.Agents.Agent` Ash resource:
  - `id` (uuid)
  - `external_id` (string, unique — the truncated hash shown in UI e.g. `agent-7f3a`)
  - `role` (atom enum: `junior-patcher | senior-architect | code-reviewer | devops`)
  - `status` (atom enum: `active | idle | blocked`, default `idle`)
  - `block_reason` (string, optional)
  - `last_seen_at` (utc_datetime, optional)
  - `inserted_at`, `updated_at`
- [x] Add calculated attributes: `queries_24h` (count of audit entries in last 24h), `compliance_rate` (followed+success / total \* 100 over 30 days)
- [x] Implement actions: `create`, `read`, `list`, `touch` (upserts `last_seen_at`, flips status to `active`), `block` (sets `status: blocked` + `block_reason`, devops only), `unblock` (devops only)
- [x] Define `genieos.Audit.Entry` Ash resource:
  - `id` (uuid)
  - `agent_id` (uuid, belongs_to Agent)
  - `action` (atom enum: `query | execute | propose`)
  - `target_id` (string — ADR id or Skill id)
  - `target_type` (atom enum: `adr | skill`)
  - `outcome` (atom enum: `followed | success | flagged | denied | ignored`)
  - `latency_ms` (integer, nullable)
  - `governed_by` (array of string — ADR ids that were evaluated during this invocation)
  - `invocation_context` (map, nullable — snapshot of agent's arguments)
  - `inserted_at`
- [x] Implement `genieos.Audit.log/1` — creates an `Entry` record. Must never raise — wrap in `Task.start` so audit failures never block the caller
- [x] Add `Ash.Notifier` on ADR and Skill resources to call `genieos.Audit.log/1` after every mutating action
- [x] Define `genieos.Agents` and `genieos.Audit` domains
- [x] Write migrations; write unit tests including the "audit failure does not raise" invariant
- [x] `[BLOCKING]` All tests pass

---

## Slice 4 — Embeddings pipeline

> Goal: every ADR and Skill has a pgvector embedding. Semantic search returns
> relevant records in < 50ms for a 500-record corpus.

- [x] Add `embedding vector(1536)` column to `adrs` table (OpenAI `text-embedding-3-small` dimension)
- [x] Add `embedding vector(1536)` column to `skills` table
- [x] Add ivfflat index on both after initial bulk embed: `CREATE INDEX ON adrs USING ivfflat (embedding vector_cosine_ops) WITH (lists = 100)`
- [x] Implement `genieos.Embeddings.Client` behaviour with two implementations:
  - `genieos.Embeddings.OpenAIClient` — calls `POST https://api.openai.com/v1/embeddings` via `req`, reads `OPENAI_API_KEY` from env
  - `genieos.Embeddings.OllamaClient` — calls local Ollama `/api/embeddings` endpoint. If using Ollama, use `nomic-embed-text` (768d) and adjust vector column size accordingly
  - Active implementation selected by `EMBEDDING_PROVIDER` env var (`openai` default, `ollama` opt-in)
- [x] Implement `genieos.Embeddings.Workers.EmbedADR` Oban worker:
  - Takes `%{adr_id: uuid}` args
  - Fetches ADR, builds embedding text: `"#{title}\n#{decision_statement}\n#{rationale}"`
  - Calls embedding client, writes result to `adrs.embedding`
- [x] Implement `genieos.Embeddings.Workers.EmbedSkill` Oban worker:
  - Takes `%{skill_id: uuid}` args
  - Builds embedding text: `"#{name}\n#{description}"`
  - Writes result to `skills.embedding`
- [x] Add `Ash.Notifier` on ADR and Skill `create` and `update` to enqueue the appropriate Oban worker
- [x] Implement `genieos.Search.semantic_search_adrs/2` — takes `(query_string, limit)`, embeds the query, runs `ORDER BY embedding <=> $1 LIMIT $2` via raw Ecto query, returns ADR list with `:similarity_score` virtual field (populated as `1 - cosine_distance`)
- [x] Implement `genieos.Search.semantic_search_skills/2` — same pattern for skills
- [x] Implement `genieos.Search.conflict_check/1` — takes `%{title: string, decision_statement: string}`, runs `semantic_search_adrs` for top 5, returns those with `similarity_score > 0.82` as potential conflicts
- [x] Implement `genieos.Search.trigram_fallback_adrs/2` — plain `pg_trgm` text search used when embeddings are unavailable (graceful degradation in Slice 12)
- [x] Write a test for `conflict_check` using fixture ADRs — verify semantically similar decisions are surfaced; dissimilar ones are not
- [ ] `[PERF]` `semantic_search_adrs` must return in < 50ms for a 500-record corpus — validate with `Benchee`, document result in `BENCHMARKS.md`
- [x] `[BLOCKING]` All tests pass; benchmark meets target

---

## Slice 5 — Rust graph engine (NIF)

> Goal: the in-memory graph is populated with ADR and Skill nodes and governance
> edges. Traversal for a given skill returns its active enforcement rules in < 5ms
> for a graph of 10,000 nodes and 50,000 edges.

- [x] Define Rust structs in `native/genieos_graph/src/`:
  - `NodeType` enum: `Decision | Skill`
  - `EdgeType` enum: `Precondition | Constraint | Audit | Approval`
  - `PreconditionMeta`: `{ argument_name, argument_type, validation_expr: Option<String> }`
  - `ConstraintMeta`: `{ assertion_module, assertion_fn }`
  - `AuditMeta`: `{ fields: Vec<String>, retention_days: Option<u32> }`
  - `ApprovalMeta`: `{ trigger_context, approver_roles: Vec<String> }`
  - `EdgeMeta` enum wrapping the four above
  - `GraphEdge`: `{ id, source_id, target_id, edge_type, enforcement_active, meta }`
  - `GraphNode`: `{ id, node_type, label }`
  - `Graph`: `DashMap<String, GraphNode>` for nodes + `DashMap<String, Vec<GraphEdge>>` for adjacency (keyed by `target_id` / skill id)
- [x] Export NIF functions via `rustler`:
  - `add_node(id, node_type, label) :: :ok | {:error, binary}`
  - `remove_node(id) :: :ok`
  - `add_edge(edge_map) :: :ok | {:error, binary}`
  - `remove_edge(edge_id) :: :ok`
  - `update_edge_enforcement(edge_id, active) :: :ok`
  - `get_edges_for_skill(skill_id) :: [edge_map]` — returns `enforcement_active: true` edges only
  - `get_all_edges_for_skill(skill_id) :: [edge_map]` — returns all edges including inactive
  - `get_outbound_edges_for_decision(decision_id) :: [edge_map]` — used by impact analysis
  - `set_enforcement_active_for_decision(decision_id, active) :: :ok` — flips all outbound edges from an ADR in one pass
  - `node_count() :: non_neg_integer`
  - `edge_count() :: non_neg_integer`
  - `ping() :: :ok`
- [x] Implement `genieos.Graph` Elixir module — thin wrapper that encodes/decodes between Elixir maps and the NIF, provides typed function signatures, and logs errors without raising
- [x] Define `genieos.Graph.Edge` Ash resource:
  - `id` (uuid)
  - `source_id` (string — ADR id)
  - `target_id` (string — Skill id)
  - `edge_type` (atom enum: `precondition | constraint | audit | approval`)
  - `enforcement_active` (boolean, default `false` — only `true` when source ADR is `accepted`)
  - `metadata` (map, JSONB — one of the four metadata shapes)
  - `created_by` (string — user id)
  - `inserted_at`, `updated_at`
- [x] Add `Ash.Notifier` on `GraphEdge` create/update/delete to call the corresponding NIF function
- [x] Replace the stub in `ADR.accept` action with the real call to `genieos.Graph.set_enforcement_active_for_decision/2`
- [x] Implement `genieos.Graph.Loader` — supervised `Task` that runs on application start, reads all `GraphEdge` records + ADR/Skill records from the database, calls `add_node`/`add_edge` to populate the in-memory graph
- [x] Implement `genieos.Graph.Supervisor` — if the Loader crashes, restarts it and re-populates the graph from the database
- [ ] `[PERF]` `get_edges_for_skill/1` must return in < 5ms for a graph with 10,000 nodes and 50,000 edges — validate with a Rust `criterion` benchmark, document in `BENCHMARKS.md`
- [x] Write Elixir integration tests: add nodes and edges via NIF, query them, verify returned structure
- [x] Write Rust unit tests for each NIF function
- [x] `[BLOCKING]` All tests pass; NIF loads without errors on `mix compile`; benchmark meets target

---

## Slice 6 — MCP server and skill execution

> Goal: agents can connect to genieos over MCP, query ADRs, execute skills with full
> runtime enforcement, and receive structured responses.

- [x] Implement `genieos.MCP.Router` — a Phoenix controller handling `POST /mcp`. Parses JSON-RPC 2.0 envelope (`jsonrpc`, `method`, `params`, `id`), dispatches to the appropriate handler module, returns JSON-RPC response
- [x] Implement `genieos.MCP.AuthPlug` — validates `Authorization: Bearer <token>` against the Agent registry. Sets `conn.assigns.current_agent`. Returns JSON-RPC error `-32001` (unauthorized) if absent or invalid. Calls `genieos.Agents.touch/1` on every successful auth
- [x] Add rate limiting in `AuthPlug`: 100 requests per minute per agent token using an ETS-based sliding window counter. Return JSON-RPC error `-32002` (rate limited) when exceeded
- [x] Implement `[AGENT-FACING]` MCP method `genieos/query_decisions`:
  - Params: `{ query: string, limit?: integer (default 5) }`
  - Calls `genieos.Search.semantic_search_adrs/2`
  - Logs audit entry: action `query`, outcome `followed`
  - Returns: `{ decisions: [ADR], latency_ms: integer }`
  - `[PERF]` End-to-end p95 latency < 100ms including query embedding
- [x] Implement `[AGENT-FACING]` MCP method `genieos/list_skills`:
  - Returns all `certified` skills with `input_schema` — the MCP tool catalogue
  - No audit log entry (read-only discovery)
- [x] Implement `[AGENT-FACING]` MCP method `genieos/execute_skill`:
  - Params: `{ skill_id: string, arguments: map, agent_id: string, context: map }`
  - Step 1: verify skill exists and is `certified` — return error if not
  - Step 2: verify agent role is allowed to execute this skill (destructive check)
  - Step 3: `genieos.Graph.get_edges_for_skill(skill_id)` — get active governance edges
  - Step 4: evaluate `Precondition` edges — for each: check `arguments[argument_name]` exists and is non-null; if `validation_expr` present, evaluate it. On failure: log `denied`, return `{ status: "blocked", blocked_by: adr_id, adr_title: string, adr_rationale: string, missing_argument: string, validation_rule: string }`
  - Step 5: evaluate `Approval` edges — if `context.environment` matches `trigger_context`: create `ApprovalRequest`, log `flagged`, return `{ status: "pending_approval", request_id: string, approver_roles: [string], governed_by: string }`
  - Step 6: register `Constraint` edges as post-execution assertions in a local map
  - Step 7: collect field lists from `Audit` edges for enriched logging
  - Step 8: execute via `genieos.Skills.Executor.run/2` with `timeout_ms` enforcement
  - Step 9: evaluate `Constraint` assertions against result — on failure: log `denied`, return constraint violation error
  - Step 10: call `genieos.Skills.increment_execution/2`
  - Step 11: log `success` with `governed_by` list of all ADR ids evaluated
  - Returns: `{ status: "success", result: any, latency_ms: integer, governed_by: [string] }`
  - `[PERF]` Graph traversal + precondition evaluation adds < 5ms over bare execution time
- [x] Implement `genieos.Skills.Executor` — dispatches on `execution_type`:
  - `:elixir` — `Code.eval_string/2` in a sandboxed binding. Only reachable on `certified` skills; certification is the human security gate
  - `:shell` — `System.cmd/3` wrapped in `Task.yield/2` with `timeout_ms` enforcement
  - `:http` — builds and fires HTTP request via `req`, using `execution_body` as a JSON config `{ method, url, headers, body_template }`
- [x] Define `genieos.MCP.ApprovalRequest` Ash resource:
  - `id` (uuid)
  - `skill_id` (string)
  - `agent_id` (string)
  - `governed_by` (string — ADR id)
  - `approver_roles` (array of string)
  - `status` (atom enum: `pending | approved | rejected | timed_out`, default `pending`)
  - `invocation_context` (map)
  - `requested_at` (utc_datetime)
  - `resolved_at` (utc_datetime, nullable)
  - `resolved_by` (string, nullable)
- [x] Implement `[AGENT-FACING]` MCP method `genieos/get_approval_status`:
  - Params: `{ request_id: string }`
  - Returns: `{ status: string, resolved_at?: string, resolved_by?: string }`
- [x] Implement `[AGENT-FACING]` MCP method `genieos/resolve_approval`:
  - Params: `{ request_id: string, decision: "approved" | "rejected", resolved_by: string }`
  - Updates `ApprovalRequest` record, broadcasts via `Phoenix.PubSub` `"approvals:#{request_id}"` so a waiting LiveView or agent poll handler receives it
  - Role check: caller must be in the `approver_roles` list
- [x] Implement `genieos.MCP.Workers.ApprovalTimeout` Oban worker — scheduled 10 minutes after `ApprovalRequest` creation. If still `pending`, transitions to `timed_out` and broadcasts rejection
- [x] Implement `[AGENT-FACING]` MCP method `genieos/propose_adr`:
  - Params: `{ title, decision_statement, rationale, module?, tags? }`
  - Runs `genieos.Search.conflict_check/1` — if any conflict found with a `locked` ADR: log `denied`, return `{ status: "rejected", conflicts: [{ adr_id, adr_title, similarity_score }] }`
  - Otherwise: creates ADR as `proposed`, broadcasts `"adrs:changed"`, logs `flagged`, returns `{ status: "proposed", adr_id: string }`
- [x] Write integration tests for every MCP method covering the happy path and all error branches (blocked, pending approval, rate limited, unauthorized)
- [ ] `[BLOCKING]` All integration tests pass; `[PERF]` targets met

---

## Slice 7 — LiveView UI: shell and overview dashboard

> Goal: the application shell and overview dashboard are functional and connected
> to real data via LiveView subscriptions.

- [x] Set up Phoenix LiveView with a `genieosWeb.LiveHelpers` module for shared assigns (current agent, role, etc.)
- [x] Implement `genieosWeb.Layouts.App` — renders the sidebar with all nav items per DESIGN.md §4.2. The sidebar is a `LiveComponent` so it can show the amber nav badge on the Graph item (when `pending_enforcement` edges exist) and update the live agent count without a full page reload
- [x] Implement `genieosWeb.Components.Badge` function component — status, risk, and certification badges per DESIGN.md §5.3
- [x] Implement `genieosWeb.Components.ProgressBar` function component — 3px progress bar per §5.5, accepts `value` (0–100) and optional `warn` boolean
- [x] Implement `genieosWeb.Components.FilterPills` function component — accepts `options` list and `selected` value, emits `phx-click` events
- [x] Implement `genieosWeb.Components.StatusDot` function component — 6px dot in green/gray/red per §5.4
- [x] Implement `genieosWeb.Components.ConflictBar` function component — the red alert bar per §4.4, accepts `conflicts` list and `dismiss` event
- [x] Implement `genieosWeb.Components.ApprovalBar` function component — the blue approval alert bar, accepts `requests` list, Approve/Reject buttons emit `phx-click`. Subscribes the parent LiveView to `"approvals:new"` PubSub
- [x] Implement `genieosWeb.OverviewLive` at route `/`:
  - 4 stat cards: active agents, accepted ADRs, certified skills, compliance rate
  - Conflict alert bar — visible when `semantic_search` detects a proposed ADR with similarity > 0.82 against a locked ADR, or when any agent's last rejection was < 1 hour ago. Dismissed per-session via `socket.assigns.conflict_dismissed`
  - Decision registry panel with filter pills — filter applied in-memory on the LiveView assign, no server round-trip
  - Agent roster panel with live status dots
  - Skill library 3-column grid
  - Audit log panel — 10 most recent entries; "Load more" loads the next 10 (not infinite scroll)
- [x] Subscribe `OverviewLive` to PubSub topics: `"adrs:changed"`, `"skills:changed"`, `"agents:changed"`, `"audit:new"` — update assigns via `handle_info` without full remount
- [x] Write LiveView tests using `Phoenix.LiveViewTest`: assert all 4 stat cards render, filter pills update the list, "Load more" appends entries

---

## Slice 8 — LiveView UI: Decision Registry

> Goal: full CRUD for ADRs through the UI, including the 4-step New ADR form
> with live conflict checking and live preview.

- [x] Implement `genieosWeb.DecisionsLive.Index` at `/decisions` — full list with filter row (All / Accepted / Proposed / Deprecated). Click-to-navigate to show page
- [x] Implement `genieosWeb.DecisionsLive.Show` at `/decisions/:id`:
  - Full ADR record display
  - Status lifecycle action buttons (Accept, Deprecate, Supersede) with role-based visibility
  - Supersede: inline form with searchable ADR select input
  - "Governed skills" section — calls `genieos.Graph.get_outbound_edges_for_decision/1` and renders the `ImpactGraph` component (built in Slice 11)
  - For V1 this section renders "Graph view coming in v2" if Slice 11 is not yet complete
- [x] Implement `genieosWeb.Components.TagInput` — tag pill input per DESIGN.md §5.7. Accepts tags as a list assign; `phx-keyup` on Enter to add; `phx-click` on × to remove
- [x] Implement `genieosWeb.Components.ConflictChecker` — the amber conflict box per §5.9. Accepts `conflicts` list (each item has `adr_id`, `adr_title`, `similarity_score`)
- [x] Implement `genieosWeb.Components.ADRPreview` — read-only ADR card preview, identical to the agent's JSON view, rendered in the right column of the form
- [x] Implement `genieosWeb.DecisionsLive.New` at `/decisions/new` — 4-step LiveView form:
  - `socket.assigns.step` controls which step is visible (1–4)
  - **Step 1:** title, status (select), module, tags (`TagInput` component)
  - **Step 2:** decision_statement, rationale, alternatives_considered. Debounced conflict check: on `phx-change` with 500ms `phx-debounce`, call `conflict_check` and update `socket.assigns.conflicts`. Show `ConflictChecker` component
  - **Step 3:** positive_consequences, negative_consequences, links (comma-separated input), locked toggle (with amber confirmation copy: "Locking prevents agents from proposing conflicting decisions")
  - **Step 4:** read-only summary of all fields, `ADRPreview` component, "Submit for review" button (creates as `proposed`), "Accept immediately" button (visible only for `senior-architect`/`devops`)
  - "Save draft" stores form state in `socket.assigns.draft`. If user navigates away with unsaved draft, show a recoverable "You have a draft" banner on return
  - Back/Continue navigation validates required fields before advancing; shows inline errors on Continue if fields are missing
- [x] Implement `genieosWeb.DecisionsLive.Edit` at `/decisions/:id/edit` — same 4-step form pre-populated. Locked ADRs show a red banner: "This ADR is locked. Editing will affect runtime enforcement." with a required acknowledgement checkbox before form fields become editable
- [x] Write LiveView tests: step navigation, conflict checker debounce trigger, locked ADR edit acknowledgement, form submission creating an ADR record

---

## Slice 9 — LiveView UI: Skill Library and governance edge authoring

> Goal: full CRUD for Skills, the edge authoring modal, and the governance edges
> panel on the skill detail page.

- [x] Implement `genieosWeb.SkillsLive.Index` at `/skills` — 3-column grid of skill cards matching the dashboard panel
- [x] Implement `genieosWeb.SkillsLive.Show` at `/skills/:id`:
  - Full skill record
  - Certify / Reject action buttons with role check
  - Execution history panel — last 20 audit entries for this skill from `genieos.Audit`
  - **Governance edges panel** — calls `genieos.Graph.get_all_edges_for_skill/1` and renders the list of `EdgeRow` components. "Add governance rule" button opens the `EdgeModal`
- [x] Implement `genieosWeb.SkillsLive.EdgeRow` LiveComponent — one row in the governance edges panel:
  - Source ADR id (mono) + title
  - Edge type badge (precondition/constraint/audit/approval)
  - Enforcement active toggle — clicking calls `genieos.Graph.update_edge_enforcement/2` and updates the `GraphEdge` record. Toggle is disabled if source ADR is not `accepted` (shows tooltip: "Accept ADR-XXX to activate enforcement")
  - Metadata summary (e.g. "Requires: encryption_key" for precondition, "Trigger: production" for approval)
  - Delete button — removes the `GraphEdge` record and calls `genieos.Graph.remove_edge/1`
- [x] Implement `genieosWeb.SkillsLive.EdgeModal` LiveComponent — the governance edge creation modal:
  - **Step 1:** select source ADR — searchable select showing accepted ADRs only (title + id). "Why only accepted?" tooltip explains enforcement activation
  - **Step 2:** select edge type — four radio cards, each with: edge type name, one-sentence description of runtime behavior, colored left border (amber / gray / blue / red per type)
  - **Step 3:** configure metadata based on selected type:
    - Precondition: `argument_name` (select from skill's `input_schema` argument keys), `validation_expr` (optional text input with placeholder showing Elixir expression syntax)
    - Constraint: `assertion_module` (text, e.g. `genieos.Assertions.Idempotency`), `assertion_fn` (text)
    - Audit: `fields` (multi-select checkboxes from skill's argument keys), `retention_days` (number input, optional)
    - Approval: `trigger_context` (select: `production | staging | any`), `approver_roles` (multi-select checkboxes from defined roles)
  - On "Create edge" submit: create `GraphEdge` Ash record → `Ash.Notifier` fires NIF `add_edge` call automatically → broadcast `"skills:changed"` PubSub → close modal → refresh edge list
  - On modal dismiss without submission: no record created, no NIF call made
- [x] Implement `genieosWeb.SkillsLive.New` at `/skills/new` — 4-step form:
  - **Step 1:** name (snake_case validated with live inline error), description, version, risk level
  - **Step 2:** `input_schema` — `<textarea>` with JSON. On `phx-blur`: parse JSON and show the argument list as a read-only preview ("Arguments: query (string), limit (integer)"). Show inline error if JSON is invalid
  - **Step 3:** execution_type selector (three radio cards: Elixir / Shell / HTTP each with description), execution_body `<textarea>`, timeout_ms number input
  - **Step 4:** read-only summary, "Submit for certification review" button (transitions to `review`)
- [x] Write LiveView tests: edge modal happy path (all four edge types), edge modal cancel (no record created), enforcement toggle, skill form step navigation

---

## Slice 10 — LiveView UI: agents, audit log, approval flow, and settings

> Goal: remaining UI pages are functional. Human approval flow works end-to-end
> in the browser.

- [x] Implement `genieosWeb.AgentsLive.Index` at `/agents` — table with columns: status dot, agent id (mono), role, queries 24h, compliance rate (bar + %), last active (relative time)
- [x] Implement `genieosWeb.AgentsLive.SlideOver` LiveComponent — agent detail panel, opens on row click without page navigation:
  - Agent id, role, status, block reason (if blocked)
  - Compliance rate bar + percentage
  - List of skills the agent is authorized to execute (derived from role + skill policies)
  - Last 30 audit entries for this agent
  - Block / Unblock button (visible to `devops` role only) — opens a confirm dialog with a required `block_reason` text input
- [x] Implement `genieosWeb.AuditLive.Index` at `/audit` — full-page table using `Phoenix.LiveView.stream/3` for efficient large-list rendering:
  - Filter by: agent (select), action type (All / Query / Execute / Propose), outcome (All / Followed / Success / Flagged / Denied), date range (from/to date inputs)
  - Filters update URL query params via `push_patch` so filter state is bookmarkable and shareable
  - Export CSV button — streams audit entries for the current filter as a CSV download (no pagination required for export)
- [x] Implement `genieosWeb.SettingsLive` at `/settings`:
  - Sub-nav with four sections (linked by URL hash): Agent roles, Policy rules, Embedding model, MCP server
  - **Agent roles:** list all defined roles; add/remove roles via inline form; each role shows its allowed/blocked skill risk levels
  - **Policy rules:** list global constraints; add via form (select role, select constraint type, select skill or risk level); remove with confirmation
  - **Embedding model:** radio select (OpenAI / Ollama); API key input field for OpenAI (masked); Ollama endpoint URL input; "Test connection" button fires a test embedding call and shows success/failure inline
  - **MCP server:** current MCP endpoint URL (read-only); API key list (create new, copy, revoke); a pre-formatted code block showing the Cursor `.cursor/mcp.json` config snippet with a copy-to-clipboard button
- [x] Add the `ApprovalBar` component to `genieosWeb.Layouts.App` — subscribes to `"approvals:new"` PubSub, shows pending approval requests on every page, stacks max 2 visible, collapses extras into "N more pending" link to a dedicated approval page
- [x] Implement `genieosWeb.ApprovalsLive` at `/approvals` — full list of pending approval requests with Approve/Reject buttons, invocation context details, and governing ADR info
- [x] Write LiveView tests: slide-over open/close, audit log filter + URL param update, settings MCP config copy button, approval bar rendering and dismiss

---

## Slice 11 — Static impact graph visualization

> Goal: a read-only SVG on the ADR detail page shows which skills an ADR governs
> and what edge types connect them. Zero JavaScript dependencies.
> **use skill svg-animations**

- [x] Add NIF function `get_outbound_edges_for_decision(decision_id) :: [edge_map]` to the Rust graph engine (returns all edges where `source_id == decision_id`, both active and inactive)
- [x] Implement `genieos.Graph.ImpactQuery` — calls the NIF and enriches the result by fetching skill names from the database for display
- [x] Implement `genieosWeb.Components.ImpactGraph` as a pure SVG function component (no JavaScript, no xyflow):
  - Central ADR node: circle, 48px, stroke color based on status (green = accepted, amber = proposed)
  - Skill nodes: rectangles, 140×40px, arranged in a vertical fan to the right of the ADR node
  - Edges: SVG `<path>` drawn as straight lines or simple curves, colored by edge type per DESIGN.md edge color tokens
  - Edge midpoint labels: `<text>` element showing edge type name
  - Edge type legend below the graph: colored line segments with labels
  - Each skill node is an SVG `<a>` link to `/skills/:id`
  - Layout algorithm: vertical spacing = `(total_skills - 1) * 60px`, evenly distributed around the ADR center Y. No external layout library
- [x] Embed `ImpactGraph` in `genieosWeb.DecisionsLive.Show` in a "Governed skills" section. Show "No governance edges yet. Add one from the skill page." empty state
- [x] Handle the case where an ADR governs > 8 skills: render the first 8 and show "+ N more" text (linking to the full graph view, which in V2 will be the interactive canvas)
- [x] Write component tests: seed an ADR with 3 edges of different types; assert the SVG renders the correct number of `rect` and `path` elements

---

## Slice 12 — Observability and hardening

> Goal: the application is observable in production, handles all failure modes
> gracefully, and is ready for real agent traffic.

- [x] Add `Telemetry` instrumentation to all MCP handlers — emit `[:genieos, :mcp, :request, :stop]` with `%{latency_ms: integer, method: string, outcome: atom}`
- [x] Add `Telemetry` instrumentation to NIF graph traversal calls — emit `[:genieos, :graph, :traversal, :stop]` with `%{skill_id: string, edge_count: integer, duration_us: integer}`
- [x] Add `Telemetry` instrumentation to embedding calls — emit `[:genieos, :embeddings, :request, :stop]` with `%{provider: atom, latency_ms: integer, success: boolean}`
- [x] Implement `genieos.Telemetry` — attaches all handlers, logs structured JSON to stdout (compatible with Datadog / Grafana / Vector)
- [x] Add `GET /health` endpoint — returns `{ status: "ok", graph_nodes: integer, graph_edges: integer, oban_queue_depth: integer, embedding_provider: string }`
- [x] Add `GET /ready` endpoint — returns `200` only after `Graph.Loader` has finished populating the in-memory graph. Returns `503` during startup. Used as a Kubernetes readiness probe
- [x] Implement graceful degradation for embedding failures — if embedding call fails or times out (3 second timeout): fall back to `trigram_fallback_adrs/2` and include `"warning": "semantic search degraded — using text fallback"` in the MCP response. Never return an error to the agent solely because the embedding service is down
- [x] Implement graceful degradation for NIF failures — if any NIF call raises or returns `{:error, _}`: log the error via `Logger.error/2`, return an empty edge list (fail open — agents can still execute skills with a warning), never crash the calling process
- [x] Add `genieos.Graph.Supervisor` — supervises the `Graph.Loader` task; on crash, re-runs the loader from the database
- [x] Configure `Oban.Web` (the Oban dashboard) at `/oban` behind `BasicAuth` plug (credentials from env vars)
- [x] Write smoke tests in `test/smoke/` that run against a live `docker-compose` stack:
  - `smoke_mcp_query_test.exs` — registers an agent, calls `genieos/query_decisions`, asserts a non-empty response
  - `smoke_mcp_execute_test.exs` — calls `genieos/execute_skill` on a skill with a precondition edge; asserts the block response contains ADR title and rationale
  - `smoke_mcp_propose_test.exs` — proposes an ADR that conflicts with a locked ADR; asserts auto-rejection
  - `smoke_approval_test.exs` — calls a skill with an approval edge in production context; asserts `pending_approval` status; resolves approval; asserts execution completes
- [ ] `[BLOCKING]` All smoke tests pass against the `docker-compose` stack

---

## Slice 13 — Deployment and local MCP sidecar

> Goal: genieos ships as a Docker image usable as a local Cursor/VSCode sidecar
> and as a central team server.

- [ ] Write production `Dockerfile` — three stages:
  - Stage 1 (Rust builder): `FROM rust:1.78-slim` — compiles the NIF `.so` file
  - Stage 2 (Elixir builder): `FROM elixir:1.16-slim` — copies compiled NIF, runs `mix release`
  - Stage 3 (runtime): `FROM debian:bookworm-slim` — copies OTP release, sets `CMD`
- [ ] Write `docker-compose.prod.yml` — app container + `postgres:16` with pgvector + optional `ollama` service (activated by `EMBEDDING_PROVIDER=ollama` env var)
- [ ] Implement `mix genieos.gen.mcp_config` Mix task — prints the correctly-formatted JSON snippet for `.cursor/mcp.json` or `.vscode/settings.json`, using the running server's URL and a prompt for the API key
- [ ] Implement `mix genieos.seed` Mix task — inserts a minimal fixture dataset so a fresh install has something useful immediately:
  - 5 ADRs: "Use Ash for all data access" (accepted, locked), "PostgreSQL + pgvector" (accepted), "Oban for background jobs" (accepted), "All errors must be logged with structured context" (accepted), "Production deploys require human approval" (accepted, locked)
  - 4 Skills: `run_migrations` (certified, safe), `lint_codebase` (certified, safe), `deploy_production` (certified, destructive), `semantic_search` (certified, safe)
  - 2 governance edges: ADR "Production deploys require human approval" → `deploy_production` (approval edge, trigger: production), ADR "Use Ash for all data access" → `run_migrations` (precondition edge, argument: `ash_context`)
- [ ] Implement `mix genieos.export` Mix task — exports all ADRs, Skills, and GraphEdges as a JSON file to stdout (foundation for V2 Skill Marketplace)
- [ ] Implement `mix genieos.import` Mix task — imports from a JSON file produced by `export`. Skips duplicates by `(id, version)`. Logs a summary: "Imported 12 ADRs, 8 Skills, 5 edges. Skipped 3 duplicates."
- [ ] Write `BENCHMARKS.md` — documents the validated results for all `[PERF]` items: semantic search latency, NIF traversal latency, MCP execute overhead
- [ ] Write `README.md`:
  - One-paragraph product description
  - 5-minute quickstart: `docker-compose up`, `mix genieos.seed`, configure Cursor
  - MCP method reference table (method name, params, returns, example)
  - Environment variable reference table
  - Link to DESIGN.md and ROADMAP.md
- [ ] Add `CHANGELOG.md` with `v1.0.0` entry listing all shipped capabilities
- [ ] `[BLOCKING]` Cold start: `docker-compose up && curl /ready` returns `200` within 60 seconds in a clean environment with no pre-built images

---

## Slice 14 — Governance Debugger

> Goal: a LiveView UI where developers simulate `genieos/execute_skill` against any
> certified skill, role, and argument set without executing the skill. Every governance
> step is traced: edge fetch, precondition evaluation, approval trigger check, constraint
> registration. Helps teams understand agent blocks before production.

- [x] Implement `Genieos.MCP.Handlers.ExecuteSkill.dry_run/4` — runs enforcement steps 1–7
  (identical to `handle/2`) but stops before `Executor.run`. Returns a structured trace:
  `{:ok, %{outcome, steps, block_data, approval_data}}` where `outcome` is
  `:would_execute | :blocked | :pending_approval | :not_found | :forbidden`
- [x] Implement `GenieosWeb.DebuggerLive` at `GET /debugger` — two-column layout:
  - Left: form with skill picker (certified skills), agent role picker, context environment
    input, dynamic argument inputs rendered from the selected skill's `input_schema.properties`
  - Right: empty state before first run; step-by-step trace after; outcome banner at top
- [x] Trace step rendering:
  - Skill lookup: skill name, version, risk badge — green on pass, red on fail
  - Role check: role vs. skill risk — "skipped" for safe, "denied" for junior-patcher on destructive
  - Edge fetch: count of active governance edges, breakdown by edge type
  - Precondition steps (one per edge): argument name, value provided, validation expr, pass/fail
  - Approval check: triggered/not triggered — shows approver roles and governing ADR on trigger
  - Constraint registration: count of registered post-execution constraints (info only)
- [x] Outcome banner: green "Would execute" / amber "Would require approval from [roles]" / red "Blocked by [ADR-ID]: [title]"
- [x] Add "Debugger" nav link to sidebar
- [x] Write LiveView test: seed a skill with a precondition edge, submit debugger form with
  missing argument, assert trace shows failed precondition step and blocked outcome

---

## Slice 15 — Webhook notifications for approvals

> Goal: when an `ApprovalRequest` is created, genieos POSTs a structured JSON payload to a
> configurable webhook URL (Slack-compatible or generic HTTP). Humans are notified immediately
> without polling the dashboard.

- [ ] Add `APPROVAL_WEBHOOK_URL` environment variable (optional — webhook disabled if unset)
- [ ] Implement `Genieos.MCP.Workers.ApprovalWebhook` — Oban worker that POSTs the notification payload:
  ```json
  { "event": "approval_required", "request_id": "...", "skill_name": "...",
    "agent_id": "...", "approver_roles": [...], "governed_by": "ADR-XXX",
    "adr_title": "...", "expires_at": "...", "review_url": "https://..." }
  ```
  - Auto-detects Slack incoming webhook format (URL contains `hooks.slack.com`) and wraps
    in `{"text": "..."}` with a formatted message block
  - 5-second timeout. On failure: 3 retries with exponential backoff (Oban `:unique` not needed)
  - Never crashes the approval flow — enqueued from a `Task.start` after the audit log enqueue
- [ ] Enqueue `ApprovalWebhook` from `Genieos.MCP.Handlers.ExecuteSkill` when approval is created
- [ ] Add `PHX_HOST` base URL to webhook `review_url` so approvers can click directly to `/approvals`
- [ ] Add webhook URL input to `SettingsLive` "Integrations" section with a "Send test" button
  that fires a `%{event: "test", message: "genieos webhook connected"}` POST
- [ ] Write unit tests: payload shape for generic and Slack formats, no-op when URL is nil,
  worker retries on HTTP 5xx

---

## Slice 16 — Markdown guidance on skills

> Goal: enrich every skill with an optional prose `guidance` field authored in Markdown.
> The UI renders it beautifully via `mdex`. The MCP `genieos/list_skills` response includes
> the raw markdown so agents can read usage instructions, gotchas, and examples before
> deciding to call a skill — without hallucinating how it works.

- [x] Add `guidance` (`:string`, optional) attribute to `Genieos.Skills.Skill` Ash resource
- [x] Generate and run migration: `mix ash_postgres.generate_migrations`
- [x] Accept `guidance` in the `:create` and `:update` actions
- [x] Add `guidance` markdown textarea to `SkillsLive.New` (step 2 — details) with
  `phx-debounce="400"` and a live preview panel rendered via `MDEx.to_html!/1`
- [x] Render guidance in `SkillsLive.Show` below the metadata section — rendered HTML via
  `MDEx.to_html!/1`, wrapped in a `.g-prose` container styled to match the design system
- [ ] Add `guidance` markdown textarea to the skill edit flow
- [x] Return `guidance` (raw markdown string, `null` if absent) in `genieos/list_skills`
  MCP response alongside existing fields — `[AGENT-FACING]`
- [ ] Update `README.md` MCP method reference table for `genieos/list_skills` — `[AGENT-FACING]`
- [ ] Write tests: guidance renders as HTML in `SkillsLive.Show`, MCP response includes
  `guidance` field, nil guidance returns `null` in response

---

## Slice 17 — Context skills

> Goal: introduce a `:context` skill type — a pure-markdown document with no execution body.
> Agents call `genieos/get_context` with a topic slug and receive rendered prose: conventions,
> runbooks, compliance guides. Context skills participate in the governance graph — an ADR can
> require an agent to fetch a context skill before executing a destructive execution skill.

- [x] Add `skill_type` attribute (`:atom`, `one_of: [:execution, :context]`, default `:execution`)
  to `Genieos.Skills.Skill`
- [x] Generate and run migration
- [x] `:context` skills: `execution_body` and `execution_type` are `allow_nil?: true`;
  `guidance` (markdown body) is required and `allow_nil?: false`
- [x] Add `Genieos.MCP.Handlers.GetContext` handler — `[AGENT-FACING]`
  - Params: `%{"topic" => slug_or_id}`
  - Matches by `id` first, then by slugified `name` (`String.downcase |> String.replace(" ", "_")`)
  - Returns `{:ok, %{id, name, guidance_markdown, guidance_html}}`
  - Returns `{:error, -32602, "Context skill not found"}` if no match
- [x] Register `genieos/get_context` in `Genieos.MCP.Router`
- [x] `genieos/list_skills` includes `:context` skills with `skill_type` field — `[AGENT-FACING]`
- [x] `SkillsLive.New` renders a `:context`-specific form when "Context document" type is selected:
  hides execution fields, shows a full-height markdown editor with live preview
- [x] `SkillsLive.Show` detects `:context` skills and renders the guidance document full-width
  instead of the execution body panel
- [x] Allow a `precondition` governance edge from an ADR to a `:context` skill, enforcing that
  `context.fetched_context` contains the context skill's id before an execution skill proceeds
  (extend `execute_skill` enforcement step 4 to check this)
- [x] Update `README.md` with `genieos/get_context` method reference — `[AGENT-FACING]`
- [x] Write tests: `GetContext` handler by id and by slug, not-found error, MCP list includes
  context skills, governance edge blocks execution when context not pre-fetched

---

## Definition of done for v1.0.0

All of the following must be true before tagging `v1.0.0`:

- [ ] All `[BLOCKING]` items in every slice are checked
- [ ] All `[PERF]` targets validated and documented in `BENCHMARKS.md`
- [ ] `mix test` passes with coverage ≥ 80% (measured by `excoveralls`)
- [ ] `mix credo --strict` passes with zero issues
- [ ] `mix dialyzer` passes with zero warnings
- [ ] Cold start to first successful MCP `/query_decisions` response in < 60 seconds
- [ ] An agent calling `genieos/execute_skill` on a skill with a `precondition` edge, missing the required argument, receives a structured block response containing the governing ADR's `id`, `title`, and `rationale`
- [ ] A `proposed` ADR semantically similar to a `locked` ADR is auto-rejected by `genieos/propose_adr` before a human ever sees it
- [ ] `mix genieos.seed` followed by a fresh agent connection produces a `followed` audit outcome on the first `genieos/query_decisions` call, with no human intervention
- [ ] `README.md`, `DESIGN.md`, `ROADMAP.md`, `BENCHMARKS.md`, and `CHANGELOG.md` are complete and accurate

---

## Explicitly out of scope for v1

Do not start, partially implement, or add stub code for any of the following:

- LiveSvelte + xyflow Governance Canvas (interactive drag-and-drop graph authoring)
- Skill pipeline visual builder
- Automatic ADR generation from Slack or GitHub activity
- Cross-project Skill Marketplace
- Session-tracked fine-tuning pipeline
- AshGraphQL layer (AshJsonApi only in v1)
- Multi-tenancy or organization isolation
- SSO or enterprise auth (API key auth only in v1)
- `Oban.Pro` features beyond basic Oban
