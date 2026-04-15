defmodule Genieos.Graph.Edge do
  use Ash.Resource,
    otp_app: :genieos,
    domain: Genieos.Graph,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    notifiers: [Genieos.Graph.Notifier]

  postgres do
    table "graph_edges"
    repo Genieos.Repo
  end

  actions do
    defaults [:read]

    create :create do
      accept [:source_id, :target_id, :edge_type, :enforcement_active, :metadata, :created_by]
    end

    update :update do
      accept [:enforcement_active, :metadata]
    end

    # Hard-delete is permitted for graph edges (devops only — see policy below).
    # Rule 4.8: ADRs and Skills are never hard-deleted; GraphEdge records may be.
    destroy :destroy do
      primary? true
    end
  end

  policies do
    policy action(:read) do
      authorize_if always()
    end

    policy action([:create, :update, :destroy]) do
      authorize_if actor_attribute_equals(:role, :senior_architect)
      authorize_if actor_attribute_equals(:role, :devops)
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :source_id, :string, allow_nil?: false, public?: true
    attribute :target_id, :string, allow_nil?: false, public?: true

    attribute :edge_type, :atom,
      constraints: [one_of: [:precondition, :constraint, :audit, :approval]],
      allow_nil?: false,
      public?: true

    # Starts false — flipped to true when the governing ADR is accepted.
    attribute :enforcement_active, :boolean, default: false, public?: true

    # One of: PreconditionMeta, ConstraintMeta, AuditMeta, ApprovalMeta (stored as JSONB).
    attribute :metadata, :map, default: %{}, public?: true

    attribute :created_by, :string, public?: true

    timestamps()
  end
end
