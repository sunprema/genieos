defmodule Genieos.Test.Factories do
  @moduledoc "Test factory helpers for seeding data without going through authorization."

  @senior %{id: "factory-senior", role: :senior_architect}

  # ── Helpers ───────────────────────────────────────────────────────────────

  def valid_adr_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        title: "Use Ash for all data access",
        decision_statement: "We will use Ash Framework for all data access.",
        rationale: "Ash provides a consistent, policy-enforced data layer.",
        author: "test-factory"
      },
      overrides
    )
  end

  # ── ADR factories ──────────────────────────────────────────────────────────

  def seed_proposed_adr!(title, opts \\ []) do
    attrs =
      valid_adr_attrs(%{
        title: title,
        locked: Keyword.get(opts, :locked, false)
      })

    Genieos.Decisions.create_adr!(attrs, authorize?: false)
  end

  def seed_accepted_adr!(title, opts \\ []) do
    adr = seed_proposed_adr!(title, opts)
    {:ok, accepted} = Genieos.Decisions.accept_adr(adr, actor: @senior)
    Genieos.Decisions.get_adr!(accepted.id, authorize?: false)
  end

  def seed_locked_adr!(title) do
    seed_accepted_adr!(title, locked: true)
  end

  # ── Agent factories ───────────────────────────────────────────────────────

  def valid_agent_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        external_id: "agent-#{:crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)}",
        role: :junior_patcher
      },
      overrides
    )
  end

  def seed_agent!(opts \\ []) do
    attrs =
      valid_agent_attrs(%{
        role: Keyword.get(opts, :role, :junior_patcher),
        external_id:
          Keyword.get(opts, :external_id, "agent-#{System.unique_integer([:positive])}")
      })

    Genieos.Agents.create_agent!(attrs, authorize?: false)
  end

  # ── Skill factories ────────────────────────────────────────────────────────

  def valid_skill_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        name: "run_migrations",
        description: "Runs pending database migrations.",
        version: "1.0.0",
        risk: :safe,
        execution_type: :elixir,
        input_schema: %{"type" => "object", "properties" => %{}},
        execution_body: ":ok"
      },
      overrides
    )
  end

  def seed_pending_skill!(name, opts \\ []) do
    attrs =
      valid_skill_attrs(%{
        name: name,
        risk: Keyword.get(opts, :risk, :safe)
      })

    Genieos.Skills.create_skill!(attrs, authorize?: false)
  end

  def seed_certified_skill!(name, opts \\ []) do
    skill = seed_pending_skill!(name, opts)
    {:ok, certified} = Genieos.Skills.certify_skill(skill, actor: @senior)
    Genieos.Skills.get_skill!(certified.id, authorize?: false)
  end

  def seed_context_skill!(name) do
    attrs = %{
      name: name,
      description: "Context document: #{name}",
      version: "1.0.0",
      risk: :safe,
      skill_type: :context,
      input_schema: %{"type" => "object", "properties" => %{}},
      guidance: "## #{name}\n\nThis is a context skill for testing.\n\n- Rule 1\n- Rule 2"
    }

    skill = Genieos.Skills.create_skill!(attrs, authorize?: false)
    {:ok, certified} = Genieos.Skills.certify_skill(skill, actor: @senior)
    Genieos.Skills.get_skill!(certified.id, authorize?: false)
  end

  def seed_precondition_edge!(adr, skill, opts \\ []) do
    {:ok, edge} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{
            argument_name: Keyword.fetch!(opts, :argument_name),
            argument_type: Keyword.get(opts, :argument_type, "string"),
            validation_expr: Keyword.get(opts, :validation_expr)
          }
        },
        authorize?: false
      )

    edge
  end

  def seed_context_precondition_edge!(adr, skill, context_skill) do
    {:ok, edge} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{
            context_skill_id: context_skill.id,
            adr_title: adr.title,
            adr_rationale: adr.rationale
          }
        },
        authorize?: false
      )

    edge
  end
end
