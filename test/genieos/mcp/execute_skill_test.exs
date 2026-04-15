defmodule Genieos.MCP.ExecuteSkillTest do
  use Genieos.DataCase, async: false

  # async: false — shares NIF global state and ETS rate limit table.

  import Genieos.Test.Factories

  @senior %{id: "factory-senior", role: :senior_architect}

  setup do
    Genieos.Graph.Native.reset_graph()

    agent = seed_agent!(role: :junior_patcher)

    senior_agent =
      seed_agent!(
        role: :senior_architect,
        external_id: "senior-#{System.unique_integer([:positive])}"
      )

    {:ok, agent: agent, senior_agent: senior_agent}
  end

  # ── Skill not found / not certified ────────────────────────────────────────

  test "returns error for unknown skill_id" do
    agent = seed_agent!()

    assert {:error, -32_602, msg} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{"skill_id" => "nonexistent-id", "arguments" => %{}, "context" => %{}},
               agent
             )

    assert msg =~ "not found"
  end

  test "returns error for pending (uncertified) skill", %{agent: agent} do
    skill = seed_pending_skill!("deploy_uncertified")

    assert {:error, -32_602, _} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
               agent
             )
  end

  # ── Role check ────────────────────────────────────────────────────────────

  test "junior_patcher cannot execute destructive skills", %{agent: agent} do
    skill = seed_certified_skill!("rm_prod_db", risk: :destructive)

    assert {:error, -32_001, _} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
               agent
             )
  end

  test "senior_architect can execute destructive skills", %{senior_agent: agent} do
    skill = seed_certified_skill!("destroy_env", risk: :destructive)

    assert {:ok, %{status: "success"}} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
               agent
             )
  end

  # ── Precondition enforcement ──────────────────────────────────────────────

  test "blocks when required argument is missing", %{agent: agent} do
    adr = seed_accepted_adr!("PII Encryption")
    skill = seed_certified_skill!("encrypt_data")

    {:ok, _} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{"argument_name" => "encryption_key", "argument_type" => "string"},
          created_by: "test"
        },
        authorize?: false
      )

    assert {:error, -32_003, reason} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
               agent
             )

    assert reason.blocked_by == adr.id
    assert reason.missing_argument == "encryption_key"
    assert is_binary(reason.adr_title)
    assert is_binary(reason.adr_rationale)
  end

  test "blocks when validation_expr fails", %{agent: agent} do
    adr = seed_accepted_adr!("Encryption Key Length")
    skill = seed_certified_skill!("encrypt_data_validated")

    {:ok, _} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{
            "argument_name" => "encryption_key",
            "argument_type" => "string",
            "validation_expr" => "String.length(v) == 64"
          },
          created_by: "test"
        },
        authorize?: false
      )

    # Short key — should fail validation
    assert {:error, -32_003, reason} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{
                 "skill_id" => skill.id,
                 "arguments" => %{"encryption_key" => "short"},
                 "context" => %{}
               },
               agent
             )

    assert reason.validation_rule == "String.length(v) == 64"
  end

  test "allows execution with valid argument passing validation_expr", %{agent: agent} do
    adr = seed_accepted_adr!("Encryption Key Required")
    skill = seed_certified_skill!("encrypt_valid")

    {:ok, _} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{
            "argument_name" => "encryption_key",
            "validation_expr" => "String.length(v) == 64"
          },
          created_by: "test"
        },
        authorize?: false
      )

    assert {:ok, %{status: "success"}} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{
                 "skill_id" => skill.id,
                 "arguments" => %{"encryption_key" => String.duplicate("a", 64)},
                 "context" => %{}
               },
               agent
             )
  end

  test "inactive edges are not enforced", %{agent: agent} do
    adr = seed_accepted_adr!("Inactive Rule")
    skill = seed_certified_skill!("inactive_skill")

    {:ok, _} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: false,
          metadata: %{"argument_name" => "required_arg"},
          created_by: "test"
        },
        authorize?: false
      )

    # Inactive edges excluded from NIF — should succeed without argument
    assert {:ok, %{status: "success"}} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
               agent
             )
  end

  # ── Approval edge ─────────────────────────────────────────────────────────

  test "suspends execution when approval edge triggers", %{agent: agent} do
    adr = seed_accepted_adr!("Production Deploy Approval")
    skill = seed_certified_skill!("deploy_to_prod")

    {:ok, _} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :approval,
          enforcement_active: true,
          metadata: %{
            "trigger_context" => %{"environment" => "production"},
            "approver_roles" => ["senior_architect"]
          },
          created_by: "test"
        },
        authorize?: false
      )

    assert {:ok, %{status: "pending_approval", request_id: request_id}} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(
               %{
                 "skill_id" => skill.id,
                 "arguments" => %{},
                 "context" => %{"environment" => "production"}
               },
               agent
             )

    assert is_binary(request_id)

    # Verify request was persisted
    {:ok, request} = Genieos.MCP.get_approval_request(request_id, authorize?: false)
    assert request.status == :pending
    assert request.skill_id == skill.id
  end

  # ── Success path ──────────────────────────────────────────────────────────

  test "successful execution creates audit entry", %{agent: agent} do
    skill = seed_certified_skill!("audit_me")

    {:ok, %{status: "success"}} =
      Genieos.MCP.Handlers.ExecuteSkill.handle(
        %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
        agent
      )

    # Audit write is async — give it a moment
    Process.sleep(50)

    entries = Genieos.Audit.list_for_agent!(agent.id, authorize?: false)
    assert Enum.any?(entries, &(&1.outcome == :success and &1.target_id == skill.id))
  end

  test "successful execution increments skill execution counter", %{agent: agent} do
    skill = seed_certified_skill!("count_me")
    initial = skill.executions

    {:ok, %{status: "success"}} =
      Genieos.MCP.Handlers.ExecuteSkill.handle(
        %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
        agent
      )

    updated = Genieos.Skills.get_skill!(skill.id, authorize?: false)
    assert updated.executions == initial + 1
  end

  test "response includes governed_by list", %{agent: agent} do
    adr = seed_accepted_adr!("Governance Rule")
    skill = seed_certified_skill!("governed_skill")

    {:ok, _} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{"argument_name" => "ctx"},
          created_by: "test"
        },
        authorize?: false
      )

    {:ok, response} =
      Genieos.MCP.Handlers.ExecuteSkill.handle(
        %{
          "skill_id" => skill.id,
          "arguments" => %{"ctx" => "value"},
          "context" => %{}
        },
        agent
      )

    assert adr.id in response.governed_by
  end

  test "missing skill_id param returns error" do
    agent = seed_agent!()

    assert {:error, -32_602, _} =
             Genieos.MCP.Handlers.ExecuteSkill.handle(%{}, agent)
  end
end
