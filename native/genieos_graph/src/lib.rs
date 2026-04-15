mod edge;
mod graph;
mod node;

use graph::GRAPH;

use edge::GraphEdge;

mod atoms {
    rustler::atoms! {
        ok,
    }
}

/// Elixir-facing representation of an edge.
/// `meta` is a JSON string — Elixir encodes with `Jason.encode!` before calling
/// and decodes with `Jason.decode!` after receiving.
#[derive(rustler::NifMap)]
struct EdgeMap {
    id: String,
    source_id: String,
    target_id: String,
    edge_type: String,
    enforcement_active: bool,
    meta: String,
}

impl From<&GraphEdge> for EdgeMap {
    fn from(e: &GraphEdge) -> Self {
        EdgeMap {
            id: e.id.clone(),
            source_id: e.source_id.clone(),
            target_id: e.target_id.clone(),
            edge_type: e.edge_type.clone(),
            enforcement_active: e.enforcement_active,
            meta: e.meta.to_string(),
        }
    }
}

impl From<EdgeMap> for GraphEdge {
    fn from(m: EdgeMap) -> Self {
        let meta = serde_json::from_str(&m.meta).unwrap_or(serde_json::Value::Null);
        GraphEdge {
            id: m.id,
            source_id: m.source_id,
            target_id: m.target_id,
            edge_type: m.edge_type,
            enforcement_active: m.enforcement_active,
            meta,
        }
    }
}

// ── NIF functions ─────────────────────────────────────────────────────────────

#[rustler::nif]
fn ping() -> rustler::Atom {
    atoms::ok()
}

#[rustler::nif]
fn add_node(id: String, node_type: String, label: String) -> rustler::Atom {
    GRAPH.add_node(id, node_type, label);
    atoms::ok()
}

#[rustler::nif]
fn remove_node(id: String) -> rustler::Atom {
    GRAPH.remove_node(&id);
    atoms::ok()
}

#[rustler::nif]
fn add_edge(edge: EdgeMap) -> rustler::Atom {
    GRAPH.add_edge(GraphEdge::from(edge));
    atoms::ok()
}

#[rustler::nif]
fn remove_edge(edge_id: String) -> rustler::Atom {
    GRAPH.remove_edge(&edge_id);
    atoms::ok()
}

#[rustler::nif]
fn update_edge_enforcement(edge_id: String, active: bool) -> rustler::Atom {
    GRAPH.update_edge_enforcement(&edge_id, active);
    atoms::ok()
}

/// Returns only `enforcement_active: true` edges — called on every MCP execute.
#[rustler::nif]
fn get_edges_for_skill(skill_id: String) -> Vec<EdgeMap> {
    GRAPH
        .get_edges_for_skill(&skill_id)
        .iter()
        .map(EdgeMap::from)
        .collect()
}

/// Returns all edges including inactive — used by the LiveView edge inspector.
#[rustler::nif]
fn get_all_edges_for_skill(skill_id: String) -> Vec<EdgeMap> {
    GRAPH
        .get_all_edges_for_skill(&skill_id)
        .iter()
        .map(EdgeMap::from)
        .collect()
}

/// Returns all outbound edges from a decision — used by impact analysis.
#[rustler::nif]
fn get_outbound_edges_for_decision(decision_id: String) -> Vec<EdgeMap> {
    GRAPH
        .get_outbound_edges_for_decision(&decision_id)
        .iter()
        .map(EdgeMap::from)
        .collect()
}

/// Flips enforcement_active on all edges outbound from `decision_id`.
/// Called when an ADR is accepted or deprecated.
#[rustler::nif]
fn set_enforcement_active_for_decision(decision_id: String, active: bool) -> rustler::Atom {
    GRAPH.set_enforcement_active_for_decision(&decision_id, active);
    atoms::ok()
}

#[rustler::nif]
fn node_count() -> usize {
    GRAPH.node_count()
}

#[rustler::nif]
fn edge_count() -> usize {
    GRAPH.edge_count()
}

/// Test helper — wipes the global graph state between tests.
/// Never call from application code.
#[rustler::nif]
fn reset_graph() -> rustler::Atom {
    GRAPH.clear();
    atoms::ok()
}

rustler::init!("Elixir.Genieos.Graph.Native");
