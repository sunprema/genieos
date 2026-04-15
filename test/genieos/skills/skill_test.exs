defmodule Genieos.Skills.SkillTest do
  use Genieos.DataCase, async: true

  import Genieos.Test.Factories

  @senior %{id: "agent-senior", role: :senior_architect}
  @devops %{id: "agent-devops", role: :devops}
  @junior %{id: "agent-junior", role: :junior_patcher}

  # ── create ────────────────────────────────────────────────────────────────

  describe "create_skill/2" do
    test "creates a skill with valid attributes" do
      assert {:ok, skill} = Genieos.Skills.create_skill(valid_skill_attrs(), actor: @senior)
      assert skill.name == "run_migrations"
      assert skill.status == :pending
      assert skill.executions == 0
      assert skill.success_count == 0
    end

    test "any role can create a skill" do
      assert {:ok, _skill} = Genieos.Skills.create_skill(valid_skill_attrs(), actor: @junior)
    end

    test "rejects non-snake_case name" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Skills.create_skill(
                 valid_skill_attrs(%{name: "RunMigrations"}),
                 actor: @senior
               )
    end

    test "rejects name starting with a digit" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Skills.create_skill(
                 valid_skill_attrs(%{name: "1_bad_name"}),
                 actor: @senior
               )
    end

    test "rejects name with hyphens" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Skills.create_skill(
                 valid_skill_attrs(%{name: "run-migrations"}),
                 actor: @senior
               )
    end

    test "rejects invalid semver" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Skills.create_skill(
                 valid_skill_attrs(%{version: "v1.0"}),
                 actor: @senior
               )
    end

    test "accepts valid semver" do
      assert {:ok, _} =
               Genieos.Skills.create_skill(
                 valid_skill_attrs(%{version: "2.10.3"}),
                 actor: @senior
               )
    end

    test "returns error when required fields are missing" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Skills.create_skill(%{name: "run_migrations"}, actor: @senior)
    end
  end

  # ── read / list ───────────────────────────────────────────────────────────

  describe "list_skills/1 and get_skill/2" do
    test "lists all skills" do
      seed_pending_skill!("skill_one")
      seed_pending_skill!("skill_two")

      assert {:ok, skills} = Genieos.Skills.list_skills(actor: @senior)
      names = Enum.map(skills, & &1.name)
      assert "skill_one" in names
      assert "skill_two" in names
    end

    test "get_skill returns a specific skill by id" do
      skill = seed_pending_skill!("specific_skill")
      assert {:ok, found} = Genieos.Skills.get_skill(skill.id, actor: @senior)
      assert found.id == skill.id
    end
  end

  # ── certify ───────────────────────────────────────────────────────────────

  describe "certify_skill/2" do
    test "senior architect can certify a skill" do
      skill = seed_pending_skill!("deploy_production")
      assert {:ok, certified} = Genieos.Skills.certify_skill(skill, actor: @senior)
      assert certified.status == :certified
    end

    test "devops can certify a skill" do
      skill = seed_pending_skill!("deploy_production")
      assert {:ok, certified} = Genieos.Skills.certify_skill(skill, actor: @devops)
      assert certified.status == :certified
    end

    test "junior patcher cannot certify a skill" do
      skill = seed_pending_skill!("deploy_production")

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Skills.certify_skill(skill, actor: @junior)
    end
  end

  # ── reject ────────────────────────────────────────────────────────────────

  describe "reject_skill/3" do
    test "senior architect can reject a skill" do
      skill = seed_pending_skill!("bad_skill")

      assert {:ok, rejected} =
               Genieos.Skills.reject_skill(skill, "Insecure implementation", actor: @senior)

      assert rejected.status == :rejected
    end

    test "junior patcher cannot reject a skill" do
      skill = seed_pending_skill!("bad_skill")

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Skills.reject_skill(skill, "reason", actor: @junior)
    end

    test "rejection_reason is required" do
      skill = seed_pending_skill!("bad_skill")

      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Skills.reject_skill(skill, nil, actor: @senior)
    end
  end

  # ── increment_execution ───────────────────────────────────────────────────

  describe "increment_execution/3" do
    test "increments executions counter" do
      skill = seed_certified_skill!("lint_codebase")
      assert {:ok, updated} = Genieos.Skills.increment_execution(skill, false, actor: @senior)
      assert updated.executions == 1
      assert updated.success_count == 0
    end

    test "increments both counters on success" do
      skill = seed_certified_skill!("lint_codebase")
      assert {:ok, updated} = Genieos.Skills.increment_execution(skill, true, actor: @senior)
      assert updated.executions == 1
      assert updated.success_count == 1
    end

    test "accumulates correctly over multiple calls" do
      skill = seed_certified_skill!("lint_codebase")
      {:ok, s1} = Genieos.Skills.increment_execution(skill, true, actor: @senior)
      {:ok, s2} = Genieos.Skills.increment_execution(s1, true, actor: @senior)
      {:ok, s3} = Genieos.Skills.increment_execution(s2, false, actor: @senior)
      assert s3.executions == 3
      assert s3.success_count == 2
    end

    test "junior patcher cannot increment execution on destructive skills" do
      skill = seed_certified_skill!("deploy_production", risk: :destructive)

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Skills.increment_execution(skill, false, actor: @junior)
    end

    test "junior patcher can increment execution on safe skills" do
      skill = seed_certified_skill!("lint_codebase", risk: :safe)
      assert {:ok, _} = Genieos.Skills.increment_execution(skill, false, actor: @junior)
    end
  end

  # ── success_rate calculation ──────────────────────────────────────────────

  describe "success_rate calculation" do
    test "returns 0.0 when no executions" do
      skill = seed_pending_skill!("new_skill")
      {:ok, loaded} = Genieos.Skills.get_skill(skill.id, load: [:success_rate], actor: @senior)
      assert loaded.success_rate == 0.0
    end

    test "calculates correct rate after executions" do
      skill = seed_certified_skill!("lint_codebase")
      {:ok, s1} = Genieos.Skills.increment_execution(skill, true, actor: @senior)
      {:ok, s2} = Genieos.Skills.increment_execution(s1, true, actor: @senior)
      {:ok, _s3} = Genieos.Skills.increment_execution(s2, false, actor: @senior)

      {:ok, loaded} =
        Genieos.Skills.get_skill(skill.id, load: [:success_rate], actor: @senior)

      assert_in_delta loaded.success_rate, 66.666, 0.01
    end
  end
end
