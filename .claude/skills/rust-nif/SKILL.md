---
name: rust-nif
description: "Use this skill working with Rust NIF using Rustler."
---

Rust NIF patterns

### 6.1 Never call the NIF directly — always through `genieos.Graph`

```elixir
# Correct
genieos.Graph.get_edges_for_skill(skill_id)

# Wrong — bypasses error handling and type decoding
genieos.Graph.Native.get_edges_for_skill(skill_id)
```

### 6.2 Every NIF call is wrapped in try/rescue with fail-open semantics

```elixir
defmodule genieos.Graph do
  def get_edges_for_skill(skill_id) do
    try do
      case Native.get_edges_for_skill(skill_id) do
        {:ok, raw_edges} ->
          {:ok, Enum.map(raw_edges, &decode_edge/1)}
        {:error, reason} ->
          Logger.error("[Graph] get_edges_for_skill failed: #{inspect(reason)}, skill_id=#{skill_id}")
          {:ok, []}
      end
    rescue
      e ->
        Logger.error("[Graph] NIF crash in get_edges_for_skill: #{Exception.message(e)}")
        {:ok, []}
    end
  end
end
```

### 6.3 Encoding/decoding between Elixir and Rust

The NIF receives and returns plain Elixir maps and binaries — not structs. Encode
before calling, decode after:

```elixir
defp encode_edge(%genieos.Graph.Edge{} = edge) do
  %{
    "id" => edge.id,
    "source_id" => edge.source_id,
    "target_id" => edge.target_id,
    "edge_type" => Atom.to_string(edge.edge_type),
    "enforcement_active" => edge.enforcement_active,
    "metadata" => Jason.encode!(edge.metadata)
  }
end

defp decode_edge(raw) do
  %{
    id: raw["id"],
    source_id: raw["source_id"],
    target_id: raw["target_id"],
    edge_type: String.to_existing_atom(raw["edge_type"]),
    enforcement_active: raw["enforcement_active"],
    metadata: Jason.decode!(raw["metadata"])
  }
end
```

### 6.4 The NIF holds global state shared across all processes

The `DashMap` in the Rust NIF is a singleton initialized when the NIF loads.
All Elixir processes share the same graph state. Consequences:

- Reads (`get_edges_for_skill`) are cheap and concurrent — `DashMap` handles this.
- Writes (`add_edge`, `remove_edge`) affect all callers immediately. They must be
  correct the first time.
- Never hold a `&mut` reference across a Rustler NIF boundary. Rustler's NIF
  functions must be stateless from the Erlang scheduler's perspective.

### 6.5 Rust struct definitions

```rust
// native/genieos_graph/src/edge.rs

#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum EdgeType {
    Precondition,
    Constraint,
    Audit,
    Approval,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PreconditionMeta {
    pub argument_name: String,
    pub argument_type: String,
    pub validation_expr: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GraphEdge {
    pub id: String,
    pub source_id: String,  // ADR id
    pub target_id: String,  // Skill id
    pub edge_type: EdgeType,
    pub enforcement_active: bool,
    pub meta: serde_json::Value,
}
```
