defmodule Genieos.Audit.Entry do
  use Ash.Resource,
    otp_app: :genieos,
    domain: Genieos.Audit,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "audit_entries"
    repo Genieos.Repo
  end

  actions do
    defaults [:read]

    create :create do
      accept [
        :agent_id,
        :action,
        :target_id,
        :target_type,
        :outcome,
        :latency_ms,
        :governed_by,
        :invocation_context
      ]
    end
  end

  policies do
    policy action(:read) do
      authorize_if always()
    end

    policy action(:create) do
      authorize_if always()
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :action, :atom,
      constraints: [one_of: [:query, :execute, :propose]],
      allow_nil?: false,
      public?: true

    attribute :target_id, :string, allow_nil?: false, public?: true

    attribute :target_type, :atom,
      constraints: [one_of: [:adr, :skill]],
      allow_nil?: false,
      public?: true

    attribute :outcome, :atom,
      constraints: [one_of: [:followed, :success, :flagged, :denied, :ignored]],
      allow_nil?: false,
      public?: true

    attribute :latency_ms, :integer, public?: true

    attribute :governed_by, {:array, :string}, default: [], public?: true

    attribute :invocation_context, :map, public?: true

    create_timestamp :inserted_at
  end

  relationships do
    belongs_to :agent, Genieos.Agents.Agent,
      allow_nil?: true,
      public?: true
  end
end
