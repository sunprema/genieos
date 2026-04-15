use dashmap::DashMap;
use once_cell::sync::Lazy;

use crate::edge::GraphEdge;
use crate::node::GraphNode;

/// The in-memory governance graph.
///
/// Four DashMaps give O(1) access for the three hot queries:
///   - `edges_by_target`  — `get_edges_for_skill` (MCP enforcement path)
///   - `edges_by_source`  — `set_enforcement_active_for_decision` + impact queries
///   - `edges_by_id`      — `remove_edge`, `update_edge_enforcement`
///   - `nodes`            — existence checks and label lookups
///
/// All DashMap operations are sharded-lock — concurrent reads never block each other.
pub struct Graph {
    pub nodes: DashMap<String, GraphNode>,
    pub edges_by_id: DashMap<String, GraphEdge>,
    /// skill_id → Vec<GraphEdge>
    pub edges_by_target: DashMap<String, Vec<GraphEdge>>,
    /// adr_id → Vec<edge_id>
    pub edges_by_source: DashMap<String, Vec<String>>,
}

/// Global singleton — initialised once when the NIF loads.
pub static GRAPH: Lazy<Graph> = Lazy::new(Graph::new);

impl Graph {
    pub fn new() -> Self {
        Graph {
            nodes: DashMap::new(),
            edges_by_id: DashMap::new(),
            edges_by_target: DashMap::new(),
            edges_by_source: DashMap::new(),
        }
    }

    pub fn add_node(&self, id: String, node_type: String, label: String) {
        self.nodes.insert(
            id.clone(),
            GraphNode {
                id,
                node_type,
                label,
            },
        );
    }

    pub fn remove_node(&self, id: &str) {
        self.nodes.remove(id);
    }

    pub fn add_edge(&self, edge: GraphEdge) {
        let edge_id = edge.id.clone();
        let source_id = edge.source_id.clone();
        let target_id = edge.target_id.clone();

        self.edges_by_target
            .entry(target_id)
            .or_default()
            .push(edge.clone());

        self.edges_by_source
            .entry(source_id)
            .or_default()
            .push(edge_id.clone());

        self.edges_by_id.insert(edge_id, edge);
    }

    pub fn remove_edge(&self, edge_id: &str) {
        if let Some((_, edge)) = self.edges_by_id.remove(edge_id) {
            if let Some(mut edges) = self.edges_by_target.get_mut(&edge.target_id) {
                edges.retain(|e| e.id != edge_id);
            }
            if let Some(mut ids) = self.edges_by_source.get_mut(&edge.source_id) {
                ids.retain(|id| id != edge_id);
            }
        }
    }

    pub fn update_edge_enforcement(&self, edge_id: &str, active: bool) {
        // Update edges_by_id first; capture target_id before releasing the lock.
        let target_id = {
            if let Some(mut edge) = self.edges_by_id.get_mut(edge_id) {
                edge.enforcement_active = active;
                Some(edge.target_id.clone())
            } else {
                None
            }
        };

        // Mirror the update in edges_by_target so get_edges_for_skill stays consistent.
        if let Some(target_id) = target_id {
            if let Some(mut edges) = self.edges_by_target.get_mut(&target_id) {
                for e in edges.iter_mut() {
                    if e.id == edge_id {
                        e.enforcement_active = active;
                        break;
                    }
                }
            }
        }
    }

    /// Returns only `enforcement_active: true` edges — the hot enforcement path.
    pub fn get_edges_for_skill(&self, skill_id: &str) -> Vec<GraphEdge> {
        self.edges_by_target
            .get(skill_id)
            .map(|edges| {
                edges
                    .iter()
                    .filter(|e| e.enforcement_active)
                    .cloned()
                    .collect()
            })
            .unwrap_or_default()
    }

    /// Returns all edges regardless of enforcement state.
    pub fn get_all_edges_for_skill(&self, skill_id: &str) -> Vec<GraphEdge> {
        self.edges_by_target
            .get(skill_id)
            .map(|edges| edges.iter().cloned().collect())
            .unwrap_or_default()
    }

    /// Returns all outbound edges from a decision (ADR) — used by impact analysis.
    pub fn get_outbound_edges_for_decision(&self, decision_id: &str) -> Vec<GraphEdge> {
        self.edges_by_source
            .get(decision_id)
            .map(|ids| {
                ids.iter()
                    .filter_map(|id| self.edges_by_id.get(id).map(|e| e.value().clone()))
                    .collect()
            })
            .unwrap_or_default()
    }

    /// Flips `enforcement_active` on all edges outbound from `decision_id` in one pass.
    /// Called when an ADR is accepted (active = true) or deprecated (active = false).
    pub fn set_enforcement_active_for_decision(&self, decision_id: &str, active: bool) {
        let edge_ids: Vec<String> = self
            .edges_by_source
            .get(decision_id)
            .map(|ids| ids.value().clone())
            .unwrap_or_default();

        for edge_id in &edge_ids {
            self.update_edge_enforcement(edge_id, active);
        }
    }

    pub fn node_count(&self) -> usize {
        self.nodes.len()
    }

    pub fn edge_count(&self) -> usize {
        self.edges_by_id.len()
    }

    pub fn clear(&self) {
        self.nodes.clear();
        self.edges_by_id.clear();
        self.edges_by_target.clear();
        self.edges_by_source.clear();
    }
}

// ── Unit tests ───────────────────────────────────────────────────────────────

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn make_edge(id: &str, source: &str, target: &str, active: bool) -> GraphEdge {
        GraphEdge {
            id: id.to_string(),
            source_id: source.to_string(),
            target_id: target.to_string(),
            edge_type: "precondition".to_string(),
            enforcement_active: active,
            meta: json!({"argument_name": "key"}),
        }
    }

    #[test]
    fn add_and_get_active_edge() {
        let g = Graph::new();
        g.add_edge(make_edge("e1", "adr1", "skill1", true));

        let edges = g.get_edges_for_skill("skill1");
        assert_eq!(edges.len(), 1);
        assert_eq!(edges[0].id, "e1");
    }

    #[test]
    fn inactive_edges_not_returned_by_get_edges_for_skill() {
        let g = Graph::new();
        g.add_edge(make_edge("e1", "adr1", "skill1", false));

        assert!(g.get_edges_for_skill("skill1").is_empty());
        assert_eq!(g.get_all_edges_for_skill("skill1").len(), 1);
    }

    #[test]
    fn remove_edge_cleans_all_indexes() {
        let g = Graph::new();
        g.add_edge(make_edge("e1", "adr1", "skill1", true));
        g.remove_edge("e1");

        assert!(g.get_edges_for_skill("skill1").is_empty());
        assert!(g.get_outbound_edges_for_decision("adr1").is_empty());
        assert_eq!(g.edge_count(), 0);
    }

    #[test]
    fn update_edge_enforcement_mirrors_both_indexes() {
        let g = Graph::new();
        g.add_edge(make_edge("e1", "adr1", "skill1", false));
        assert!(g.get_edges_for_skill("skill1").is_empty());

        g.update_edge_enforcement("e1", true);
        assert_eq!(g.get_edges_for_skill("skill1").len(), 1);
    }

    #[test]
    fn set_enforcement_active_for_decision_flips_all_outbound_edges() {
        let g = Graph::new();
        g.add_edge(make_edge("e1", "adr1", "skill1", false));
        g.add_edge(make_edge("e2", "adr1", "skill2", false));

        g.set_enforcement_active_for_decision("adr1", true);

        assert_eq!(g.get_edges_for_skill("skill1").len(), 1);
        assert_eq!(g.get_edges_for_skill("skill2").len(), 1);
    }

    #[test]
    fn get_outbound_edges_for_decision_returns_source_edges() {
        let g = Graph::new();
        g.add_edge(make_edge("e1", "adr1", "skill1", true));
        g.add_edge(make_edge("e2", "adr2", "skill1", true));

        let outbound = g.get_outbound_edges_for_decision("adr1");
        assert_eq!(outbound.len(), 1);
        assert_eq!(outbound[0].id, "e1");
    }

    #[test]
    fn node_operations() {
        let g = Graph::new();
        g.add_node("n1".to_string(), "decision".to_string(), "Use Ash".to_string());
        assert_eq!(g.node_count(), 1);

        g.remove_node("n1");
        assert_eq!(g.node_count(), 0);
    }

    #[test]
    fn clear_resets_all_state() {
        let g = Graph::new();
        g.add_node("n1".to_string(), "decision".to_string(), "Label".to_string());
        g.add_edge(make_edge("e1", "adr1", "skill1", true));
        g.clear();

        assert_eq!(g.node_count(), 0);
        assert_eq!(g.edge_count(), 0);
    }
}
