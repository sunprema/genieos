defmodule Genieos.Skills.Skill do
  use Ash.Resource,
    otp_app: :genieos,
    domain: Genieos.Skills,
    data_layer: AshPostgres.DataLayer,
    authorizers: [Ash.Policy.Authorizer],
    notifiers: [Genieos.Audit.Notifier, Genieos.Embeddings.Notifier]

  postgres do
    table "skills"
    repo Genieos.Repo
  end

  actions do
    defaults [:read]

    create :create do
      accept [
        :name,
        :description,
        :version,
        :risk,
        :skill_type,
        :execution_type,
        :input_schema,
        :execution_body,
        :timeout_ms,
        :guidance
      ]
    end

    update :update do
      accept [
        :name,
        :description,
        :version,
        :risk,
        :skill_type,
        :execution_type,
        :input_schema,
        :execution_body,
        :timeout_ms,
        :guidance
      ]
    end

    # Certify — transitions to :certified, role-gated
    update :certify do
      require_atomic? false
      change set_attribute(:status, :certified)
      change Genieos.Skills.Changes.CertifySideEffects
    end

    # Reject — requires rejection_reason, transitions to :rejected
    update :reject do
      argument :rejection_reason, :string, allow_nil?: false
      change set_attribute(:status, :rejected)
    end

    # Submit for certification review — transitions pending → review
    update :submit_for_review do
      validate attribute_equals(:status, :pending) do
        message "only pending skills can be submitted for review"
      end

      change set_attribute(:status, :review)
    end

    # Internal — writes the pgvector embedding; never re-triggers the notifier
    update :update_embedding do
      accept [:embedding]
    end

    # Atomically increment execution counters — called by MCP execute handler
    update :increment_execution do
      argument :success, :boolean, default: false

      change atomic_update(:executions, expr(executions + 1))
      change atomic_update(:success_count, expr(success_count + if(^arg(:success), 1, 0)))
    end
  end

  policies do
    # Read and create are open to all authenticated actors
    policy action([:create, :read, :update]) do
      authorize_if always()
    end

    # Certify and reject are restricted to senior architects and devops
    policy action([:certify, :reject]) do
      authorize_if actor_attribute_equals(:role, :senior_architect)
      authorize_if actor_attribute_equals(:role, :devops)
    end

    # Destructive skills cannot be execution-tracked by junior patchers.
    # The MCP execute handler (Slice 6) checks this via Ash.can? before running.
    policy action(:increment_execution) do
      forbid_if expr(risk == :destructive and ^actor(:role) == :junior_patcher)
      authorize_if always()
    end
  end

  validations do
    validate match(:name, ~r/^[a-z][a-z0-9_]*$/),
      message: "must be snake_case (lowercase letters, digits, and underscores only)",
      where: [changing(:name)]

    validate match(:version, ~r/^\d+\.\d+\.\d+$/),
      message: "must be a valid semver string (e.g. 1.0.0)",
      where: [changing(:version)]

    validate present(:execution_body),
      message: "is required for execution skills",
      where: [attribute_equals(:skill_type, :execution)]

    validate present(:execution_type),
      message: "is required for execution skills",
      where: [attribute_equals(:skill_type, :execution)]

    validate present(:guidance),
      message: "is required for context skills",
      where: [attribute_equals(:skill_type, :context)]
  end

  attributes do
    uuid_primary_key :id

    attribute :name, :string, allow_nil?: false, public?: true

    attribute :description, :string, allow_nil?: false, public?: true

    attribute :version, :string, allow_nil?: false, public?: true

    attribute :status, :atom,
      constraints: [one_of: [:pending, :review, :certified, :rejected]],
      default: :pending,
      public?: true

    attribute :risk, :atom,
      constraints: [one_of: [:safe, :destructive]],
      allow_nil?: false,
      public?: true

    attribute :skill_type, :atom,
      constraints: [one_of: [:execution, :context]],
      default: :execution,
      public?: true

    attribute :execution_type, :atom,
      constraints: [one_of: [:elixir, :shell, :http]],
      allow_nil?: true,
      public?: true

    attribute :input_schema, :map, allow_nil?: false, public?: true

    attribute :execution_body, :string, allow_nil?: true, public?: true

    attribute :guidance, :string, allow_nil?: true, public?: true

    attribute :timeout_ms, :integer, default: 30_000, public?: true

    attribute :executions, :integer, default: 0, public?: true

    attribute :success_count, :integer, default: 0, public?: true

    attribute :embedding, :vector,
      constraints: [dimensions: 1536],
      public?: false,
      select_by_default?: false

    timestamps()
  end

  calculations do
    calculate :success_rate,
              :float,
              expr(
                if executions > 0 do
                  type(success_count, :float) / type(executions, :float) * 100.0
                else
                  0.0
                end
              )
  end
end
