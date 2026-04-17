# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs

alias Genieos.Decisions
alias Genieos.Skills

# ---------------------------------------------------------------------------
# Helper — idempotent: skip if an ADR with the same title already exists
# ---------------------------------------------------------------------------

upsert_adr! = fn attrs ->
  require Ash.Query

  existing =
    Genieos.Decisions.ADR
    |> Ash.Query.filter(title == ^attrs.title)
    |> Ash.read_one!(authorize?: false)

  if existing do
    IO.puts("  [skip] #{attrs.title} (already exists)")
    existing
  else
    {:ok, adr} = Decisions.create_adr(attrs, authorize?: false)
    IO.puts("  [create] #{adr.title}")
    adr
  end
end

accept! = fn adr ->
  if adr.status == :proposed do
    actor = %Genieos.Agents.Agent{
      id: "seed-actor",
      external_id: "seed-actor",
      role: :senior_architect,
      status: :active
    }

    {:ok, accepted} = Decisions.accept_adr(adr, actor: actor)
    IO.puts("  [accept] #{accepted.title}")
    accepted
  else
    adr
  end
end

# ---------------------------------------------------------------------------
# ADR-001 — Use Ash Framework for all data access
# ---------------------------------------------------------------------------

IO.puts("\nSeeding ADR-001...")

adr1 =
  upsert_adr!.(%{
    title: "Use Ash Framework for all data access",
    module: "Data Layer",
    tags: ["ash", "ecto", "data-layer", "architecture"],
    decision_statement:
      "All database reads and writes in the genieos application must go through Ash resources and domain functions. Raw Ecto.Repo calls are forbidden in application code. The only permitted exception is the pgvector cosine-similarity fragment query in Genieos.Search, where Ash has no native vector operator.",
    rationale:
      "Ash provides a unified API for authorization, changesets, validations, policy enforcement, and audit notifiers. Bypassing Ash means bypassing all of these: a raw Repo.insert!/2 call can silently skip authorization policies, miss audit notifier callbacks, and produce database rows that the rest of the system cannot trust. Centralising all data access in Ash ensures that every write is audited, every read is authorized, and schema changes propagate through a single code path.",
    alternatives_considered:
      "1. Allow Ecto.Repo for read-only queries where performance matters — rejected because the authorization and audit surface would be inconsistent and hard to audit.\n2. Use Ecto.Repo for internal background jobs (Oban workers) only — rejected because Oban workers often write audit entries and agent state, where policy enforcement is most critical.",
    positive_consequences:
      "Consistent authorization and policy enforcement across all data paths. Audit notifiers fire reliably on every create/update/destroy. Schema changes have a single migration pathway via mix ash_postgres.generate_migrations.",
    negative_consequences:
      "Slightly higher onboarding cost for engineers unfamiliar with Ash. Generic Ash error messages can be less descriptive than raw Ecto errors during development.",
    links: [
      "https://ash-hq.org/docs/guides/ash/latest/get-started",
      "https://hexdocs.pm/ash/Ash.Domain.html"
    ],
    author: "seed",
    locked: true
  })

accept!.(adr1)

# ---------------------------------------------------------------------------
# ADR-002 — All MCP agent requests must authenticate with a bearer token
# ---------------------------------------------------------------------------

IO.puts("\nSeeding ADR-002...")

adr2 =
  upsert_adr!.(%{
    title: "All MCP agent requests must authenticate with a bearer token",
    module: "MCP Server",
    tags: ["mcp", "auth", "security", "agents"],
    decision_statement:
      "Every request to the /mcp endpoint must include a valid bearer token in the Authorization header. The token must map to a known, non-blocked agent record in the agents table. Requests without a valid token receive a JSON-RPC -32001 Unauthorized error. There are no anonymous or guest-mode MCP calls.",
    rationale:
      "The MCP endpoint gives callers the ability to execute certified skills against production infrastructure. Without mandatory authentication it would be impossible to attribute actions to a specific agent, enforce role-based governance policies, or maintain a trustworthy audit log. An unauthenticated call cannot be governed. Requiring a bearer token is the minimum gate that makes the rest of the governance model meaningful.",
    alternatives_considered:
      "1. IP allowlist instead of bearer tokens — rejected because agents run in dynamic cloud environments with unpredictable IPs, and IP-based auth provides no identity for the audit log.\n2. Mutual TLS (mTLS) — considered for v2; rejected for v1 because it adds significant certificate management overhead before the governance model itself has been validated.\n3. API key passed as a query parameter — rejected because query parameters appear in server logs and are trivially leaked.",
    positive_consequences:
      "Every MCP action is attributable to a specific agent record. Blocked agents are immediately denied at the auth layer without reaching governance logic. The audit log always has a valid agent_id.",
    negative_consequences:
      "Developers must provision an agent record and token before testing any MCP method locally. Token rotation requires a brief window where the old token is still valid or the agent is temporarily unreachable.",
    links: [],
    author: "seed",
    locked: true
  })

accept!.(adr2)

IO.puts("\nDone. #{Ash.count!(Genieos.Decisions.ADR, authorize?: false)} ADR(s) in database.\n")

# ---------------------------------------------------------------------------
# Helper — idempotent: skip if a skill with the same name already exists
# ---------------------------------------------------------------------------

upsert_skill! = fn attrs ->
  require Ash.Query

  existing =
    Genieos.Skills.Skill
    |> Ash.Query.filter(name == ^attrs.name)
    |> Ash.read_one!(authorize?: false)

  if existing do
    IO.puts("  [skip] #{attrs.name} (already exists)")
    existing
  else
    {:ok, skill} = Skills.create_skill(attrs, authorize?: false)
    IO.puts("  [create] #{skill.name} v#{skill.version}")
    skill
  end
end

certify! = fn skill ->
  if skill.status in [:pending, :review] do
    actor = %Genieos.Agents.Agent{
      id: "seed-actor",
      external_id: "seed-actor",
      role: :senior_architect,
      status: :active
    }

    {:ok, certified} = Skills.certify_skill(skill, actor: actor)
    IO.puts("  [certify] #{certified.name}")
    certified
  else
    skill
  end
end

# ---------------------------------------------------------------------------
# SKL-001 — run_test_suite
# Run the Elixir test suite against a path and return pass/fail counts.
# Safe: read-only from a data perspective. No DB mutations, no deploys.
# ---------------------------------------------------------------------------

IO.puts("\nSeeding SKL-001...")

skill1 =
  upsert_skill!.(%{
    name: "run_test_suite",
    description:
      "Runs `mix test` against a specified path or tag filter and returns structured pass/fail/skip counts plus the full ExUnit output. " <>
        "Used by agents to verify a patch before proposing a pull request. " <>
        "Never mutates the database or filesystem beyond the test sandbox.",
    version: "1.0.0",
    risk: :safe,
    execution_type: :shell,
    timeout_ms: 120_000,
    input_schema: %{
      "type" => "object",
      "required" => ["project_root"],
      "properties" => %{
        "project_root" => %{
          "type" => "string",
          "description" => "Absolute path to the Mix project root (must contain mix.exs)"
        },
        "path_filter" => %{
          "type" => "string",
          "description" =>
            "Optional relative path or file:line to pass to `mix test`. Defaults to the full test/ directory.",
          "default" => ""
        },
        "only_tag" => %{
          "type" => "string",
          "description" =>
            "Optional ExUnit tag to run exclusively, e.g. 'smoke' or 'integration'.",
          "default" => ""
        },
        "max_failures" => %{
          "type" => "integer",
          "description" => "Stop after this many failures. 0 means run all tests.",
          "default" => 0
        }
      },
      "additionalProperties" => false
    },
    execution_body: """
    #!/usr/bin/env sh
    set -e

    cd "$PROJECT_ROOT"

    ARGS=""

    if [ -n "$PATH_FILTER" ]; then
      ARGS="$ARGS $PATH_FILTER"
    fi

    if [ -n "$ONLY_TAG" ]; then
      ARGS="$ARGS --only $ONLY_TAG"
    fi

    if [ -n "$MAX_FAILURES" ] && [ "$MAX_FAILURES" -gt 0 ]; then
      ARGS="$ARGS --max-failures $MAX_FAILURES"
    fi

    mix test --color $ARGS 2>&1
    """
  })

certify!.(skill1)

IO.puts("\nDone. #{Ash.count!(Genieos.Skills.Skill, authorize?: false)} skill(s) in database.\n")

# ---------------------------------------------------------------------------
# Graph edges — connect ADRs → Skills via typed governance edges
# ---------------------------------------------------------------------------
# Reload the records so we have current IDs regardless of skip vs create path
require Ash.Query

adr1 =
  Genieos.Decisions.ADR
  |> Ash.Query.filter(title == "Use Ash Framework for all data access")
  |> Ash.read_one!(authorize?: false)

adr2 =
  Genieos.Decisions.ADR
  |> Ash.Query.filter(title == "All MCP agent requests must authenticate with a bearer token")
  |> Ash.read_one!(authorize?: false)

skill1 =
  Genieos.Skills.Skill
  |> Ash.Query.filter(name == "run_test_suite")
  |> Ash.read_one!(authorize?: false)

upsert_edge! = fn attrs ->
  existing =
    Genieos.Graph.Edge
    |> Ash.Query.filter(
      source_id == ^attrs.source_id and
        target_id == ^attrs.target_id and
        edge_type == ^attrs.edge_type
    )
    |> Ash.read_one!(authorize?: false)

  if existing do
    IO.puts("  [skip] #{attrs.edge_type} edge #{attrs.source_id} → #{attrs.target_id}")
    existing
  else
    {:ok, edge} = Genieos.Graph.create_edge(attrs, authorize?: false)
    IO.puts("  [create] #{edge.edge_type} edge #{edge.source_id} → #{edge.target_id}")
    edge
  end
end

IO.puts("\nSeeding graph edges...")

# ADR-001 governs run_test_suite: require ash_context argument (PRECONDITION)
upsert_edge!.(%{
  source_id: adr1.id,
  target_id: skill1.id,
  edge_type: :precondition,
  enforcement_active: true,
  metadata: %{
    argument_name: "project_root",
    argument_type: "string",
    validation_expr: nil
  },
  created_by: "seed"
})

# ADR-001 also audits test runs (AUDIT edge)
upsert_edge!.(%{
  source_id: adr1.id,
  target_id: skill1.id,
  edge_type: :audit,
  enforcement_active: true,
  metadata: %{audit_fields: ["project_root", "path_filter"]},
  created_by: "seed"
})

# ADR-002 governs run_test_suite: require authentication context (CONSTRAINT edge)
upsert_edge!.(%{
  source_id: adr2.id,
  target_id: skill1.id,
  edge_type: :constraint,
  enforcement_active: true,
  metadata: %{constraint_expr: "context.agent_id != nil"},
  created_by: "seed"
})

IO.puts("\nDone. #{Ash.count!(Genieos.Graph.Edge, authorize?: false)} edge(s) in graph.\n")
