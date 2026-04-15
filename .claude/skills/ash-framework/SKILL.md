---
name: ash-framework
description: "Use this skill working with Ash Framework or any of its extensions. Always consult this when making any domain changes, features or fixes."
metadata:
  managed-by: usage-rules
---

<!-- usage-rules-skill-start -->

## Additional References

- [actions](references/actions.md)
- [aggregates](references/aggregates.md)
- [authorization](references/authorization.md)
- [calculations](references/calculations.md)
- [code_interfaces](references/code_interfaces.md)
- [code_structure](references/code_structure.md)
- [data_layers](references/data_layers.md)
- [exist_expressions](references/exist_expressions.md)
- [generating_code](references/generating_code.md)
- [migrations](references/migrations.md)
- [query_filter](references/query_filter.md)
- [querying_data](references/querying_data.md)
- [relationships](references/relationships.md)
- [testing](references/testing.md)
- [custom_types](references/custom_types.md)
- [domain_configuration](references/domain_configuration.md)
- [resource_configuration](references/resource_configuration.md)
- [best_practices](references/best_practices.md)
- [debugging_and_error_handling](references/debugging_and_error_handling.md)
- [defining_triggers](references/defining_triggers.md)
- [multi_tenancy_support](references/multi_tenancy_support.md)
- [scheduled_actions](references/scheduled_actions.md)
- [setting_up_ash_oban](references/setting_up_ash_oban.md)
- [triggering_jobs_programmatically](references/triggering_jobs_programmatically.md)
- [working_with_actors](references/working_with_actors.md)
- [debugging_form_submissions](references/debugging_form_submissions.md)
- [error_handling](references/error_handling.md)
- [form_integration](references/form_integration.md)
- [nested_forms](references/nested_forms.md)
- [union_forms](references/union_forms.md)
- [advanced_features](references/advanced_features.md)
- [check_constraints](references/check_constraints.md)
- [configuration](references/configuration.md)
- [custom_indexes](references/custom_indexes.md)
- [custom_sql_statements](references/custom_sql_statements.md)
- [foreign_keys](references/foreign_keys.md)
- [multitenancy](references/multitenancy.md)
- [ash](references/ash.md)
- [ash_ai](references/ash_ai.md)
- [ash_authentication](references/ash_authentication.md)
- [ash_graphql](references/ash_graphql.md)
- [ash_oban](references/ash_oban.md)
- [ash_phoenix](references/ash_phoenix.md)
- [ash_postgres](references/ash_postgres.md)

## Searching Documentation

```sh
mix usage_rules.search_docs "search term" -p ash -p ash_admin -p ash_ai -p ash_authentication -p ash_authentication_phoenix -p ash_cloak -p ash_graphql -p ash_oban -p ash_paper_trail -p ash_phoenix -p ash_postgres -p ash_state_machine
```

## Available Mix Tasks

- `mix ash` - Prints Ash help information
- `mix ash.codegen` - Runs all codegen tasks for any extension on any resource/domain in your application.
- `mix ash.extend` - Adds an extension or extensions to the given domain/resource
- `mix ash.gen.base_resource` - Generates a base resource. This is a module that you can use instead of `Ash.Resource`, for consistency.
- `mix ash.gen.change` - Generates a custom change module.
- `mix ash.gen.custom_expression` - Generates a custom expression module.
- `mix ash.gen.domain` - Generates an Ash.Domain
- `mix ash.gen.enum` - Generates an Ash.Type.Enum
- `mix ash.gen.gettext` - Copies Ash's .pot file for error message translation
- `mix ash.gen.preparation` - Generates a custom preparation module.
- `mix ash.gen.resource` - Generate and configure an Ash.Resource.
- `mix ash.gen.validation` - Generates a custom validation module.
- `mix ash.generate_livebook` - Generates a Livebook for each Ash domain
- `mix ash.generate_policy_charts` - Generates a Mermaid Flow Chart for a given resource's policies.
- `mix ash.generate_resource_diagrams` - Generates Mermaid Resource Diagrams for each Ash domain
- `mix ash.gettext.extract` - Extracts Ash error messages into a .pot file
- `mix ash.install` - Installs Ash into a project. Should be called with `mix igniter.install ash`
- `mix ash.migrate` - Runs all migration tasks for any extension on any resource/domain in your application.
- `mix ash.patch.extend` - Adds an extension or extensions to the given domain/resource
- `mix ash.reset` - Runs all tear down & setup tasks for any extension on any resource/domain in your application.
- `mix ash.rollback` - Runs all rollback tasks for any extension on any resource/domain in your application.
- `mix ash.setup` - Runs all setup tasks for any extension on any resource/domain in your application.
- `mix ash.tear_down` - Runs all tear_down tasks for any extension on any resource/domain in your application.
- `mix ash_admin.install` - Installs AshAdmin
- `mix ash_admin.install.docs`
- `mix ash_ai.gen.chat` - Generates the resources and views for a conversational UI backed by `ash_postgres` and `ash_oban`
- `mix ash_ai.gen.chat.docs`
- `mix ash_ai.gen.mcp` - Sets up an MCP server for your application
- `mix ash_ai.gen.mcp.docs`
- `mix ash_ai.gen.usage_rules`
- `mix ash_ai.gen.usage_rules.docs`
- `mix ash_ai.install` - Installs `AshAi`. Call with `mix igniter.install ash_ai`. Requires igniter to run.
- `mix ash_ai.install.docs`
- `mix ash_authentication.add_add_on` - Adds the provided add-on to your user resource
- `mix ash_authentication.add_strategy` - Adds the provided strategy or strategies to your user resource
- `mix ash_authentication.install` - Installs AshAuthentication. Invoke with `mix igniter.install ash_authentication`
- `mix ash_authentication.upgrade`
- `mix ash_authentication.phoenix.routes` - Prints all routes generated by AshAuthentication Phoenix
- `mix ash_authentication_phoenix.install` - Installs AshAuthenticationPhoenix. Invoke with `mix igniter.install ash_authentication_phoenix`
- `mix ash_authentication_phoenix.upgrade`
- `mix ash_graphql.install` - Installs AshGraphql. Should be run with `mix igniter.install ash_graphql`
- `mix ash_oban.install` - Installs AshOban and Oban
- `mix ash_oban.install.docs`
- `mix ash_oban.set_default_module_names` - Set module names to their default values for triggers and scheduled actions
- `mix ash_oban.set_default_module_names.docs`
- `mix ash_oban.upgrade`
- `mix ash_phoenix.gen.html` - Generates a controller and HTML views for an existing Ash resource.
- `mix ash_phoenix.gen.live` - Generates liveviews for a given domain and resource.
- `mix ash_phoenix.install` - Installs AshPhoenix into a project. Should be called with `mix igniter.install ash_phoenix`
- `mix ash_postgres.create` - Creates the repository storage
- `mix ash_postgres.drop` - Drops the repository storage for the repos in the specified (or configured) domains
- `mix ash_postgres.gen.resources` - Generates resources based on a database schema
- `mix ash_postgres.generate_migrations` - Generates migrations, and stores a snapshot of your resources
- `mix ash_postgres.install` - Installs AshPostgres. Should be run with `mix igniter.install ash_postgres`
- `mix ash_postgres.migrate` - Runs the repository migrations for all repositories in the provided (or configured) domains
- `mix ash_postgres.rollback` - Rolls back the repository migrations for all repositories in the provided (or configured) domains
- `mix ash_postgres.setup_vector` - Sets up pgvector for AshPostgres
- `mix ash_postgres.setup_vector.docs`
- `mix ash_postgres.squash_snapshots` - Cleans snapshots folder, leaving only one snapshot per resource
- `mix ash_state_machine.generate_flow_charts` - Generates Mermaid Flow Charts for each resource using `AshStateMachine`
- `mix ash_state_machine.install` - Installs AshStateMachine
- `mix ash_state_machine.install.docs`
<!-- usage-rules-skill-end -->

### 4.1 Use Ash for all data access

Every database interaction goes through Ash. Do not write raw `Ecto.Repo` calls
for reading or writing application data. The only acceptable exceptions are:

- The ivfflat pgvector cosine similarity query in `genieos.Search` — Ash has no
  vector similarity operator, so use `Ecto.Query` with `fragment/1` here only.
- `mix ecto.migrate` / `mix ecto.rollback` commands.
- `Ash.DataLayer.Ecto` internals that Ash itself generates.

If you find yourself writing `Repo.get/2`, `Repo.insert/2`, or `Repo.all/2`
for application data, stop and rewrite it as an Ash action.

### 4.2 Call actions through the domain, never the resource directly

```elixir
# Correct
genieos.Decisions.create_adr(attrs, actor: current_agent)
genieos.Decisions.accept_adr(adr, actor: current_agent)

# Wrong — never call the resource module directly from application code
genieos.Decisions.ADR
|> Ash.Changeset.for_create(:create, attrs)
|> Ash.create!()
```

The domain module owns the public API. Resource files contain schema, validations,
relationships, and policies only.

## 5. Ash patterns

### 5.1 Resource structure

```elixir
defmodule genieos.Decisions.ADR do
  use Ash.Resource,
    domain: genieos.Decisions,
    data_layer: AshPostgres.DataLayer,
    notifiers: [genieos.Audit.Notifier, Ash.Notifier.PubSub]

  postgres do
    table "adrs"
    repo genieos.Repo
  end

  attributes do
    uuid_primary_key :id
    attribute :title, :string, allow_nil?: false
    attribute :status, :atom,
      constraints: [one_of: [:proposed, :accepted, :deprecated, :superseded]],
      default: :proposed
    attribute :locked, :boolean, default: false
    attribute :module, :string
    attribute :tags, {:array, :string}, default: []
    attribute :decision_statement, :string, allow_nil?: false
    attribute :rationale, :string, allow_nil?: false
    attribute :alternatives_considered, :string
    attribute :positive_consequences, :string
    attribute :negative_consequences, :string
    attribute :links, {:array, :string}, default: []
    attribute :author, :string, allow_nil?: false
    timestamps()
  end

  relationships do
    belongs_to :superseded_by_adr, genieos.Decisions.ADR,
      source_attribute: :superseded_by,
      destination_attribute: :id
  end

  actions do
    defaults [:read]

    create :create do
      accept [:title, :status, :locked, :module, :tags,
              :decision_statement, :rationale, :alternatives_considered, :author]
    end

    update :update do
      accept [:title, :module, :tags, :decision_statement, :rationale,
              :alternatives_considered, :positive_consequences,
              :negative_consequences, :links]
    end

    # Soft delete
    update :destroy do
      change set_attribute(:status, :deprecated)
    end

    action :accept, :struct do
      constraints instance_of: __MODULE__
      run genieos.Decisions.Actions.Accept
    end

    action :supersede, :struct do
      constraints instance_of: __MODULE__
      argument :superseded_by, :uuid, allow_nil?: false
      run genieos.Decisions.Actions.Supersede
    end
  end

  policies do
    policy action(:accept) do
      authorize_if actor_attribute_equals(:role, :senior_architect)
      authorize_if actor_attribute_equals(:role, :devops)
    end

    policy action([:update, :destroy]) do
      forbid_if attribute_equals(:locked, true)
      authorize_if always()
    end

    policy action(:read) do
      authorize_if always()
    end
  end

  pub_sub do
    module genieosWeb.Endpoint
    prefix "adrs"
    publish_all :create, ["created"]
    publish_all :update, ["updated"]
  end
end
```

### 5.2 Domain module — owns the public API

```elixir
defmodule genieos.Decisions do
  use Ash.Domain

  resources do
    resource genieos.Decisions.ADR
  end

  # All callers use these functions — never the resource directly
  def create_adr(attrs, opts \\ []) do
    genieos.Decisions.ADR
    |> Ash.Changeset.for_create(:create, attrs)
    |> Ash.create(opts)
  end

  def accept_adr(%genieos.Decisions.ADR{} = adr, opts \\ []) do
    genieos.Decisions.ADR
    |> Ash.ActionInput.for_action(:accept, %{})
    |> Ash.ActionInput.set_argument(:adr_id, adr.id)
    |> Ash.run_action(opts)
  end

  def list_adrs(opts \\ []) do
    genieos.Decisions.ADR
    |> Ash.Query.for_read(:read)
    |> Ash.read(opts)
  end

  def get_adr!(id, opts \\ []) do
    genieos.Decisions.ADR |> Ash.get!(id, opts)
  end
end
```

### Custom action module pattern

```elixir
defmodule genieos.Decisions.Actions.Accept do
  use Ash.Resource.ManualAction

  def run(input, _opts, context) do
    adr_id = input.arguments.adr_id

    with {:ok, adr} <- genieos.Decisions.get_adr!(adr_id, authorize?: false),
         :ok <- validate_transition(adr.status),
         {:ok, accepted} <- do_accept(adr, context.actor) do
      # Activate all outbound governance edges for this ADR
      genieos.Graph.set_enforcement_active_for_decision(adr_id, true)
      Phoenix.PubSub.broadcast(genieos.PubSub, "adrs:changed", {:adr_accepted, accepted})
      {:ok, accepted}
    end
  end

  defp validate_transition(:proposed), do: :ok
  defp validate_transition(status), do: {:error, "Cannot accept an ADR with status #{status}"}
end
```

### 5.4 Notifier pattern for NIF/audit sync

```elixir
defmodule genieos.Graph.Notifier do
  use Ash.Notifier

  def notify(%Ash.Notifier.Notification{
    resource: genieos.Graph.Edge,
    action: %{type: :create},
    data: edge
  }) do
    genieos.Graph.add_edge(edge)
  end

  def notify(%Ash.Notifier.Notification{
    resource: genieos.Graph.Edge,
    action: %{type: :update},
    data: edge
  }) do
    genieos.Graph.update_edge_enforcement(edge.id, edge.enforcement_active)
  end

  def notify(%Ash.Notifier.Notification{
    resource: genieos.Graph.Edge,
    action: %{type: :destroy},
    data: edge
  }) do
    genieos.Graph.remove_edge(edge.id)
  end

  def notify(_), do: :ok
end
```
