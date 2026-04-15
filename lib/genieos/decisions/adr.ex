defmodule Genieos.Decisions.ADR do
  use Ash.Resource,
    otp_app: :genieos,
    domain: Genieos.Decisions,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    notifiers: [Genieos.Audit.Notifier, Genieos.Embeddings.Notifier]

  postgres do
    table "adrs"
    repo Genieos.Repo
  end

  actions do
    defaults [:read]

    create :create do
      accept [
        :title,
        :locked,
        :module,
        :tags,
        :decision_statement,
        :rationale,
        :alternatives_considered,
        :positive_consequences,
        :negative_consequences,
        :links,
        :author
      ]
    end

    update :update do
      accept [
        :title,
        :module,
        :tags,
        :decision_statement,
        :rationale,
        :alternatives_considered,
        :positive_consequences,
        :negative_consequences,
        :links
      ]
    end

    # Soft-delete — sets status to :deprecated, never hard-deletes
    update :destroy do
      change set_attribute(:status, :deprecated)
    end

    # Accept — transitions proposed → accepted, activates governance edges
    update :accept do
      require_atomic? false

      validate attribute_equals(:status, :proposed) do
        message "only proposed ADRs can be accepted"
      end

      change set_attribute(:status, :accepted)
      change Genieos.Decisions.Changes.AcceptSideEffects
    end

    # Internal — writes the pgvector embedding; never re-triggers the notifier
    update :update_embedding do
      accept [:embedding]
    end

    # Supersede — transitions accepted → superseded, records the replacing ADR
    update :supersede do
      argument :superseded_by, :uuid, allow_nil?: false

      validate attribute_equals(:status, :accepted) do
        message "only accepted ADRs can be superseded"
      end

      change set_attribute(:status, :superseded)
      change set_attribute(:superseded_by, arg(:superseded_by))
    end
  end

  policies do
    # Read and create are open to all authenticated actors
    policy action([:create, :read]) do
      authorize_if always()
    end

    # Accept and supersede are restricted to senior architects and devops
    policy action([:accept, :supersede]) do
      authorize_if actor_attribute_equals(:role, :senior_architect)
      authorize_if actor_attribute_equals(:role, :devops)
    end

    # Locked ADRs cannot be updated or soft-deleted
    policy action([:update, :destroy]) do
      forbid_if expr(locked == true)
      authorize_if always()
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :title, :string, allow_nil?: false, public?: true

    attribute :status, :atom,
      constraints: [one_of: [:proposed, :accepted, :deprecated, :superseded]],
      default: :proposed,
      public?: true

    attribute :locked, :boolean, default: false, public?: true
    attribute :module, :string, public?: true
    attribute :tags, {:array, :string}, default: [], public?: true
    attribute :decision_statement, :string, allow_nil?: false, public?: true
    attribute :rationale, :string, allow_nil?: false, public?: true
    attribute :alternatives_considered, :string, public?: true
    attribute :positive_consequences, :string, public?: true
    attribute :negative_consequences, :string, public?: true
    attribute :links, {:array, :string}, default: [], public?: true
    attribute :author, :string, allow_nil?: false, public?: true

    attribute :embedding, :vector,
      constraints: [dimensions: 1536],
      public?: false,
      select_by_default?: false

    timestamps()
  end

  relationships do
    belongs_to :superseded_by_adr, Genieos.Decisions.ADR,
      source_attribute: :superseded_by,
      destination_attribute: :id,
      public?: true
  end
end
