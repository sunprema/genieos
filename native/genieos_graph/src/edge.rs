#[derive(Debug, Clone)]
pub struct GraphEdge {
    pub id: String,
    pub source_id: String,
    pub target_id: String,
    pub edge_type: String,
    pub enforcement_active: bool,
    /// Metadata stored as a JSON value — parsed once on insert, never re-serialised
    /// inside the NIF hot path.
    pub meta: serde_json::Value,
}
