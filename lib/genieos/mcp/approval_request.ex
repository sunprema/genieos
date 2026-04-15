defmodule Genieos.MCP.ApprovalRequest do
  use Ash.Resource,
    otp_app: :genieos,
    domain: Genieos.MCP,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer]

  postgres do
    table "approval_requests"
    repo Genieos.Repo
  end

  actions do
    defaults [:read]

    create :create do
      accept [
        :agent_id,
        :skill_id,
        :adr_id,
        :arguments,
        :context,
        :approver_roles,
        :expires_at
      ]
    end

    # Approve — transitions pending → approved (devops or senior_architect)
    update :approve do
      require_atomic? false

      validate attribute_equals(:status, :pending) do
        message "only pending requests can be approved"
      end

      change set_attribute(:status, :approved)
      change set_attribute(:resolved_at, &DateTime.utc_now/0)
    end

    # Reject — transitions pending → rejected
    update :reject do
      require_atomic? false

      validate attribute_equals(:status, :pending) do
        message "only pending requests can be rejected"
      end

      change set_attribute(:status, :rejected)
      change set_attribute(:resolved_at, &DateTime.utc_now/0)
    end

    # Expire — called by ApprovalTimeout worker
    update :expire do
      require_atomic? false

      validate attribute_equals(:status, :pending) do
        message "only pending requests can expire"
      end

      change set_attribute(:status, :expired)
      change set_attribute(:resolved_at, &DateTime.utc_now/0)
    end
  end

  policies do
    policy action(:read) do
      authorize_if always()
    end

    policy action(:create) do
      authorize_if always()
    end

    policy action([:approve, :reject]) do
      authorize_if actor_attribute_equals(:role, :senior_architect)
      authorize_if actor_attribute_equals(:role, :devops)
    end

    # Expire is internal — called with authorize?: false from the timeout worker
    policy action(:expire) do
      authorize_if always()
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :agent_id, :string, allow_nil?: false, public?: true

    attribute :skill_id, :string, allow_nil?: false, public?: true

    attribute :adr_id, :string, allow_nil?: false, public?: true

    attribute :arguments, :map, default: %{}, public?: true

    attribute :context, :map, default: %{}, public?: true

    attribute :approver_roles, {:array, :string}, default: [], public?: true

    attribute :status, :atom,
      constraints: [one_of: [:pending, :approved, :rejected, :expired]],
      default: :pending,
      public?: true

    attribute :expires_at, :utc_datetime, allow_nil?: false, public?: true

    attribute :resolved_at, :utc_datetime, public?: true

    create_timestamp :inserted_at
  end
end
