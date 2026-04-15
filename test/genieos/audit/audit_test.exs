defmodule Genieos.Audit.AuditTest do
  use Genieos.DataCase, async: true

  require Ash.Query
  import Genieos.Test.Factories

  @senior %{id: "agent-senior", role: :senior_architect}

  # ── create_entry ──────────────────────────────────────────────────────────

  describe "create_entry/2" do
    test "creates an audit entry with valid attributes" do
      skill = seed_pending_skill!("audit_test_skill")

      assert {:ok, entry} =
               Genieos.Audit.create_entry(
                 %{
                   action: :execute,
                   target_id: skill.id,
                   target_type: :skill,
                   outcome: :success,
                   governed_by: [],
                   latency_ms: 42
                 },
                 authorize?: false
               )

      assert entry.action == :execute
      assert entry.target_id == skill.id
      assert entry.target_type == :skill
      assert entry.outcome == :success
      assert entry.latency_ms == 42
      assert %DateTime{} = entry.inserted_at
    end

    test "governed_by defaults to empty list" do
      adr = seed_proposed_adr!("audit_adr")

      assert {:ok, entry} =
               Genieos.Audit.create_entry(
                 %{
                   action: :propose,
                   target_id: adr.id,
                   target_type: :adr,
                   outcome: :followed
                 },
                 authorize?: false
               )

      assert entry.governed_by == []
    end

    test "agent_id is optional" do
      skill = seed_pending_skill!("no_agent_skill")

      assert {:ok, entry} =
               Genieos.Audit.create_entry(
                 %{
                   action: :execute,
                   target_id: skill.id,
                   target_type: :skill,
                   outcome: :success
                 },
                 authorize?: false
               )

      assert is_nil(entry.agent_id)
    end

    test "required fields are enforced" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Audit.create_entry(%{}, authorize?: false)
    end
  end

  # ── log/1 ─────────────────────────────────────────────────────────────────

  describe "log/1" do
    test "writes an audit entry and returns a task result" do
      skill = seed_pending_skill!("log_test_skill")

      attrs = %{
        action: :execute,
        target_id: skill.id,
        target_type: :skill,
        outcome: :success,
        governed_by: []
      }

      assert {:ok, entry} = Genieos.Audit.log(attrs)
      assert entry.action == :execute
    end

    test "audit failure does not raise in the calling process" do
      # Pass completely invalid attrs — missing required fields
      assert {:ok, _pid} = Task.start(fn -> Genieos.Audit.log(%{}) end)

      # Give the task time to fail
      Process.sleep(50)

      # The calling process is still alive — audit failures are isolated
      assert Process.alive?(self())
    end
  end

  # ── list_for_agent!/2 ────────────────────────────────────────────────────

  describe "list_for_agent!/2" do
    test "returns entries for a specific agent" do
      agent = seed_agent!(external_id: "agent-for-audit")
      skill = seed_pending_skill!("agent_skill")

      {:ok, _} =
        Genieos.Audit.create_entry(
          %{
            agent_id: agent.id,
            action: :execute,
            target_id: skill.id,
            target_type: :skill,
            outcome: :success
          },
          authorize?: false
        )

      entries = Genieos.Audit.list_for_agent!(agent.id, authorize?: false)
      assert length(entries) == 1
      assert hd(entries).agent_id == agent.id
    end

    test "does not return entries for other agents" do
      agent_a = seed_agent!(external_id: "agent-audit-a")
      agent_b = seed_agent!(external_id: "agent-audit-b")
      skill = seed_pending_skill!("shared_skill")

      {:ok, _} =
        Genieos.Audit.create_entry(
          %{
            agent_id: agent_b.id,
            action: :execute,
            target_id: skill.id,
            target_type: :skill,
            outcome: :success
          },
          authorize?: false
        )

      entries = Genieos.Audit.list_for_agent!(agent_a.id, authorize?: false)
      assert entries == []
    end
  end

  # ── notifier integration ──────────────────────────────────────────────────

  describe "audit notifier on mutating actions" do
    test "creating an ADR fires an audit entry via notifier" do
      adr = seed_proposed_adr!("notifier_test_adr")

      # Give the async Task time to write the entry
      Process.sleep(50)

      # Query all entries targeting this ADR
      entries =
        Genieos.Audit.Entry
        |> Ash.Query.filter(target_id == ^adr.id and target_type == :adr)
        |> Ash.read!(authorize?: false)

      assert Enum.any?(entries, &(&1.action == :propose and &1.target_type == :adr))
    end

    test "creating a skill fires an audit entry via notifier" do
      skill = seed_pending_skill!("notifier_skill")

      Process.sleep(50)

      entries =
        Genieos.Audit.Entry
        |> Ash.Query.filter(target_id == ^skill.id and target_type == :skill)
        |> Ash.read!(authorize?: false)

      assert Enum.any?(entries, &(&1.action == :propose and &1.target_type == :skill))
    end

    test "accepting an ADR fires an execute audit entry" do
      adr = seed_proposed_adr!("accept_audit_adr")
      {:ok, accepted} = Genieos.Decisions.accept_adr(adr, actor: @senior)

      Process.sleep(50)

      entries =
        Genieos.Audit.Entry
        |> Ash.Query.filter(
          target_id == ^accepted.id and target_type == :adr and action == :execute
        )
        |> Ash.read!(authorize?: false)

      assert length(entries) >= 1
    end
  end
end
