defmodule Genieos.Agents.Agent do
  use Ash.Resource,
    otp_app: :genieos,
    domain: Genieos.Agents,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "agents"
    repo Genieos.Repo
  end

  actions do
    defaults [:read]

    create :create do
      accept [:external_id, :role, :status, :block_reason, :last_seen_at]
    end

    update :update do
      accept [:external_id, :role, :status, :block_reason, :last_seen_at]
    end

    # Touch — flip status to active and record last_seen_at
    update :touch do
      require_atomic? false

      change set_attribute(:status, :active)

      change fn changeset, _context ->
        Ash.Changeset.force_change_attribute(changeset, :last_seen_at, DateTime.utc_now())
      end
    end

    # Block — sets status to blocked, records reason (devops only)
    update :block do
      argument :block_reason, :string, allow_nil?: false

      change set_attribute(:status, :blocked)
      change set_attribute(:block_reason, arg(:block_reason))
    end

    # Unblock — clears block state (devops only)
    update :unblock do
      require_atomic? false

      change set_attribute(:status, :idle)

      change fn changeset, _context ->
        Ash.Changeset.force_change_attribute(changeset, :block_reason, nil)
      end
    end
  end

  policies do
    policy action([:create, :read]) do
      authorize_if always()
    end

    policy action([:update, :touch]) do
      authorize_if always()
    end

    policy action([:block, :unblock]) do
      authorize_if actor_attribute_equals(:role, :devops)
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :external_id, :string, allow_nil?: false, public?: true

    attribute :role, :atom,
      constraints: [one_of: [:junior_patcher, :senior_architect, :code_reviewer, :devops]],
      allow_nil?: false,
      public?: true

    attribute :status, :atom,
      constraints: [one_of: [:active, :idle, :blocked]],
      default: :idle,
      public?: true

    attribute :block_reason, :string, public?: true

    attribute :last_seen_at, :utc_datetime, public?: true

    timestamps()
  end

  relationships do
    has_many :audit_entries, Genieos.Audit.Entry
  end

  calculations do
    calculate :compliance_rate,
              :float,
              expr(
                if entries_30d > 0 do
                  type(compliant_30d, :float) / type(entries_30d, :float) * 100.0
                else
                  0.0
                end
              )
  end

  aggregates do
    count :queries_24h, :audit_entries do
      filter expr(inserted_at >= ago(24, :hour))
    end

    count :entries_30d, :audit_entries do
      filter expr(inserted_at >= ago(30, :day))
    end

    count :compliant_30d, :audit_entries do
      filter expr(inserted_at >= ago(30, :day) and outcome in [:followed, :success])
    end
  end

  identities do
    identity :unique_external_id, [:external_id]
  end
end
