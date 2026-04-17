defmodule GenieosWeb.Slice17LiveTest do
  @moduledoc """
  Tests for Slice 17 — Context skills: GetContext handler, precondition enforcement,
  list_skills inclusion, and UI rendering.
  """

  use GenieosWeb.ConnCase, async: false

  import Genieos.Test.Factories
  import Phoenix.LiveViewTest

  alias Genieos.MCP.Handlers.GetContext
  alias Genieos.MCP.Handlers.ListSkills

  # ── GetContext handler ─────────────────────────────────────────────────────

  describe "GetContext handler" do
    test "returns context skill by id" do
      skill = seed_context_skill!("deployment_runbook")

      assert {:ok, result} = GetContext.handle(%{"topic" => skill.id}, nil)

      assert result.id == skill.id
      assert result.name == "deployment_runbook"
      assert is_binary(result.guidance_markdown)
      assert is_binary(result.guidance_html)
    end

    test "returns context skill by name slug" do
      seed_context_skill!("pii_handling_guide")

      assert {:ok, result} = GetContext.handle(%{"topic" => "pii_handling_guide"}, nil)
      assert result.name == "pii_handling_guide"
    end

    test "returns error for unknown topic" do
      assert {:error, -32_602, msg} = GetContext.handle(%{"topic" => "nonexistent"}, nil)
      assert msg =~ "not found"
    end

    test "returns error when missing topic param" do
      assert {:error, -32_602, _msg} = GetContext.handle(%{}, nil)
    end

    test "does not return execution skills" do
      skill = seed_certified_skill!("deploy_production")

      assert {:error, -32_602, _} = GetContext.handle(%{"topic" => skill.id}, nil)
    end
  end

  # ── ListSkills includes context skills ────────────────────────────────────

  describe "ListSkills handler" do
    test "includes context skills in results" do
      seed_context_skill!("some_runbook")
      seed_certified_skill!("some_execution")

      assert {:ok, %{skills: skills}} = ListSkills.handle(%{}, nil)
      types = Enum.map(skills, & &1.skill_type)

      assert :context in types
      assert :execution in types
    end

    test "context skill has guidance in response" do
      seed_context_skill!("guide_with_content")

      assert {:ok, %{skills: skills}} = ListSkills.handle(%{}, nil)
      ctx = Enum.find(skills, &(&1.name == "guide_with_content"))

      refute is_nil(ctx)
      assert is_binary(ctx.guidance)
    end
  end

  # ── Context skill precondition enforcement ────────────────────────────────

  describe "execute_skill precondition — context_skill_id" do
    test "blocks when required context not fetched" do
      agent = seed_agent!(role: :junior_patcher)
      skill = seed_certified_skill!("run_pii_migration")
      ctx_skill = seed_context_skill!("pii_handling_guide")
      adr = seed_accepted_adr!("PII Handling Policy", locked: true)

      seed_context_precondition_edge!(adr, skill, ctx_skill)

      assert {:error, -32_003, reason} =
               Genieos.MCP.Handlers.ExecuteSkill.handle(
                 %{"skill_id" => skill.id, "arguments" => %{}, "context" => %{}},
                 agent
               )

      assert reason.required_context == ctx_skill.id
      assert is_binary(reason.blocked_by)
    end

    test "allows execution when context has been fetched" do
      agent = seed_agent!(role: :junior_patcher)
      skill = seed_certified_skill!("run_safe_migration")
      ctx_skill = seed_context_skill!("migration_runbook")
      adr = seed_accepted_adr!("Migration Policy", locked: true)

      seed_context_precondition_edge!(adr, skill, ctx_skill)

      assert {:ok, %{status: "success"}} =
               Genieos.MCP.Handlers.ExecuteSkill.handle(
                 %{
                   "skill_id" => skill.id,
                   "arguments" => %{},
                   "context" => %{"fetched_context" => [ctx_skill.id]}
                 },
                 agent
               )
    end
  end

  # ── UI: New skill with context type ────────────────────────────────────────

  describe "SkillsLive.New — context skill type" do
    test "skill_type select is present on step 1", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/skills/new")

      assert render(view) =~ "Skill type"
      assert render(view) =~ "Context"
    end

    test "selecting context type shows guidance step label", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/skills/new")

      render_change(view, "validate", %{
        "skill_type" => "context",
        "name" => "",
        "description" => "",
        "version" => "1.0.0"
      })

      html = render(view)
      assert html =~ "Guidance"
    end

    test "context skill step 2 shows guidance content editor", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/skills/new")

      render_submit(view, "continue", %{
        "name" => "my_runbook",
        "description" => "A test runbook",
        "version" => "1.0.0",
        "skill_type" => "context",
        "risk" => "safe"
      })

      html = render(view)
      assert html =~ "Guidance content"
    end
  end
end
