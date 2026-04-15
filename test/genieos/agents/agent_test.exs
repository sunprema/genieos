defmodule Genieos.Agents.AgentTest do
  use Genieos.DataCase, async: true

  import Genieos.Test.Factories

  @devops %{id: "agent-devops", role: :devops}
  @senior %{id: "agent-senior", role: :senior_architect}
  @junior %{id: "agent-junior", role: :junior_patcher}

  # ── create ────────────────────────────────────────────────────────────────

  describe "create_agent/2" do
    test "creates an agent with valid attributes" do
      assert {:ok, agent} =
               Genieos.Agents.create_agent(
                 %{external_id: "agent-abc1", role: :junior_patcher},
                 actor: @senior
               )

      assert agent.external_id == "agent-abc1"
      assert agent.role == :junior_patcher
      assert agent.status == :idle
      assert is_nil(agent.block_reason)
      assert is_nil(agent.last_seen_at)
    end

    test "any role can create an agent" do
      assert {:ok, _} =
               Genieos.Agents.create_agent(
                 %{external_id: "agent-xyz9", role: :devops},
                 actor: @junior
               )
    end

    test "external_id must be unique" do
      assert {:ok, _} =
               Genieos.Agents.create_agent(%{external_id: "dup-id", role: :devops},
                 actor: @senior
               )

      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Agents.create_agent(%{external_id: "dup-id", role: :junior_patcher},
                 actor: @senior
               )
    end

    test "role is required" do
      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Agents.create_agent(%{external_id: "no-role"}, actor: @senior)
    end
  end

  # ── read / list ───────────────────────────────────────────────────────────

  describe "list_agents/1 and get_agent/2" do
    test "lists all agents" do
      seed_agent!(external_id: "agent-list-1")
      seed_agent!(external_id: "agent-list-2")

      assert {:ok, agents} = Genieos.Agents.list_agents(actor: @senior)
      ids = Enum.map(agents, & &1.external_id)
      assert "agent-list-1" in ids
      assert "agent-list-2" in ids
    end

    test "get_agent returns a specific agent by id" do
      agent = seed_agent!(external_id: "agent-specific-1")
      assert {:ok, found} = Genieos.Agents.get_agent(agent.id, actor: @senior)
      assert found.id == agent.id
    end
  end

  # ── touch ────────────────────────────────────────────────────────────────

  describe "touch_agent/2" do
    test "sets status to active and records last_seen_at" do
      agent = seed_agent!()
      assert agent.status == :idle
      assert is_nil(agent.last_seen_at)

      assert {:ok, touched} = Genieos.Agents.touch_agent(agent, actor: @junior)
      assert touched.status == :active
      assert %DateTime{} = touched.last_seen_at
    end

    test "any role can touch an agent" do
      agent = seed_agent!()
      assert {:ok, _} = Genieos.Agents.touch_agent(agent, actor: @senior)
    end
  end

  # ── block / unblock ───────────────────────────────────────────────────────

  describe "block_agent/3" do
    test "devops can block an agent with a reason" do
      agent = seed_agent!()

      assert {:ok, blocked} =
               Genieos.Agents.block_agent(agent, "Violated security policy", actor: @devops)

      assert blocked.status == :blocked
      assert blocked.block_reason == "Violated security policy"
    end

    test "junior patcher cannot block an agent" do
      agent = seed_agent!()

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Agents.block_agent(agent, "reason", actor: @junior)
    end

    test "senior architect cannot block an agent" do
      agent = seed_agent!()

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Agents.block_agent(agent, "reason", actor: @senior)
    end

    test "block_reason is required" do
      agent = seed_agent!()

      assert {:error, %Ash.Error.Invalid{}} =
               Genieos.Agents.block_agent(agent, nil, actor: @devops)
    end
  end

  describe "unblock_agent/2" do
    test "devops can unblock a blocked agent" do
      agent = seed_agent!()
      {:ok, blocked} = Genieos.Agents.block_agent(agent, "reason", actor: @devops)

      assert {:ok, unblocked} = Genieos.Agents.unblock_agent(blocked, actor: @devops)
      assert unblocked.status == :idle
      assert is_nil(unblocked.block_reason)
    end

    test "junior patcher cannot unblock an agent" do
      agent = seed_agent!()
      {:ok, blocked} = Genieos.Agents.block_agent(agent, "reason", actor: @devops)

      assert {:error, %Ash.Error.Forbidden{}} =
               Genieos.Agents.unblock_agent(blocked, actor: @junior)
    end
  end
end
