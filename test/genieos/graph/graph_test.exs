defmodule Genieos.GraphTest do
  use Genieos.DataCase, async: false

  # async: false is REQUIRED — the NIF holds global singleton state.
  # Concurrent NIF tests corrupt each other's state.

  import Genieos.Test.Factories

  @senior %{id: "factory-senior", role: :senior_architect}

  setup do
    Genieos.Graph.Native.reset_graph()
    :ok
  end

  # ── Ping ─────────────────────────────────────────────────────────────────

  test "ping returns :ok" do
    assert :ok = Genieos.Graph.ping()
  end

  # ── Node operations ───────────────────────────────────────────────────────

  test "add_node increments node_count" do
    assert Genieos.Graph.node_count() == 0
    Genieos.Graph.add_node("n1", "decision", "Use Ash")
    assert Genieos.Graph.node_count() == 1
  end

  test "remove_node decrements node_count" do
    Genieos.Graph.add_node("n1", "decision", "Use Ash")
    Genieos.Graph.remove_node("n1")
    assert Genieos.Graph.node_count() == 0
  end

  test "remove_node on missing id is a no-op" do
    assert :ok = Genieos.Graph.remove_node("nonexistent")
  end

  # ── Edge operations via NIF ───────────────────────────────────────────────

  defp build_edge_struct(id, source_id, target_id, enforcement_active \\ true) do
    %Genieos.Graph.Edge{
      id: id,
      source_id: source_id,
      target_id: target_id,
      edge_type: :precondition,
      enforcement_active: enforcement_active,
      metadata: %{"argument_name" => "key", "argument_type" => "string"}
    }
  end

  test "add_edge and get_edges_for_skill round-trip" do
    edge = build_edge_struct("e1", "adr1", "skill1")
    Genieos.Graph.add_edge(edge)

    {:ok, edges} = Genieos.Graph.get_edges_for_skill("skill1")
    assert length(edges) == 1
    [returned] = edges
    assert returned.id == "e1"
    assert returned.source_id == "adr1"
    assert returned.target_id == "skill1"
    assert returned.edge_type == :precondition
    assert returned.enforcement_active == true
    assert returned.metadata["argument_name"] == "key"
  end

  test "inactive edges are excluded from get_edges_for_skill" do
    Genieos.Graph.add_edge(build_edge_struct("e1", "adr1", "skill1", false))

    {:ok, active} = Genieos.Graph.get_edges_for_skill("skill1")
    assert active == []

    {:ok, all} = Genieos.Graph.get_all_edges_for_skill("skill1")
    assert length(all) == 1
  end

  test "remove_edge removes it from all indexes" do
    Genieos.Graph.add_edge(build_edge_struct("e1", "adr1", "skill1"))
    assert Genieos.Graph.edge_count() == 1

    Genieos.Graph.remove_edge("e1")

    assert Genieos.Graph.edge_count() == 0
    {:ok, edges} = Genieos.Graph.get_edges_for_skill("skill1")
    assert edges == []
    {:ok, outbound} = Genieos.Graph.get_outbound_edges_for_decision("adr1")
    assert outbound == []
  end

  test "update_edge_enforcement toggles active flag in both indexes" do
    Genieos.Graph.add_edge(build_edge_struct("e1", "adr1", "skill1", false))
    {:ok, []} = Genieos.Graph.get_edges_for_skill("skill1")

    Genieos.Graph.update_edge_enforcement("e1", true)

    {:ok, edges} = Genieos.Graph.get_edges_for_skill("skill1")
    assert length(edges) == 1
  end

  test "set_enforcement_active_for_decision flips all outbound edges" do
    Genieos.Graph.add_edge(build_edge_struct("e1", "adr1", "skill1", false))
    Genieos.Graph.add_edge(build_edge_struct("e2", "adr1", "skill2", false))
    Genieos.Graph.add_edge(build_edge_struct("e3", "adr2", "skill1", false))

    Genieos.Graph.set_enforcement_active_for_decision("adr1", true)

    {:ok, s1_edges} = Genieos.Graph.get_edges_for_skill("skill1")
    {:ok, s2_edges} = Genieos.Graph.get_edges_for_skill("skill2")

    # adr1 edges are now active
    assert Enum.any?(s1_edges, &(&1.id == "e1"))
    assert Enum.any?(s2_edges, &(&1.id == "e2"))

    # adr2 edge is still inactive
    refute Enum.any?(s1_edges, &(&1.id == "e3"))
  end

  test "get_outbound_edges_for_decision returns only source edges" do
    Genieos.Graph.add_edge(build_edge_struct("e1", "adr1", "skill1"))
    Genieos.Graph.add_edge(build_edge_struct("e2", "adr2", "skill1"))

    {:ok, outbound} = Genieos.Graph.get_outbound_edges_for_decision("adr1")
    assert length(outbound) == 1
    assert hd(outbound).id == "e1"
  end

  # ── Ash resource ↔ NIF sync via Notifier ─────────────────────────────────

  test "creating a GraphEdge via Ash syncs it to the NIF" do
    adr = seed_accepted_adr!("Use Ash for all data access")
    skill = seed_certified_skill!("run_migrations")

    # Pre-condition: graph empty
    {:ok, []} = Genieos.Graph.get_edges_for_skill(skill.id)

    {:ok, _edge} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{"argument_name" => "ash_context", "argument_type" => "string"},
          created_by: "test"
        },
        actor: @senior
      )

    {:ok, edges} = Genieos.Graph.get_edges_for_skill(skill.id)
    assert length(edges) == 1
    [edge] = edges
    assert edge.source_id == adr.id
    assert edge.edge_type == :precondition
    assert edge.metadata["argument_name"] == "ash_context"
  end

  test "updating enforcement_active via Ash syncs to NIF" do
    adr = seed_accepted_adr!("Use Ash for all data access")
    skill = seed_certified_skill!("run_migrations")

    {:ok, edge} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: false,
          metadata: %{}
        },
        actor: @senior
      )

    {:ok, []} = Genieos.Graph.get_edges_for_skill(skill.id)

    Genieos.Graph.update_edge(edge, %{enforcement_active: true}, actor: @senior)

    {:ok, edges} = Genieos.Graph.get_edges_for_skill(skill.id)
    assert length(edges) == 1
  end

  test "destroying a GraphEdge via Ash removes it from the NIF" do
    adr = seed_accepted_adr!("Use Ash for all data access")
    skill = seed_certified_skill!("run_migrations")

    {:ok, edge} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{}
        },
        actor: @senior
      )

    {:ok, edges} = Genieos.Graph.get_edges_for_skill(skill.id)
    assert length(edges) == 1

    Genieos.Graph.destroy_edge(edge, actor: @senior)

    {:ok, edges_after} = Genieos.Graph.get_edges_for_skill(skill.id)
    assert edges_after == []
  end

  test "ADR accept activates all outbound NIF edges via set_enforcement_active_for_decision" do
    adr = seed_proposed_adr!("Use Ash for all data access")
    skill = seed_certified_skill!("run_migrations")

    # Create edge inactive (ADR not yet accepted)
    {:ok, _edge} =
      Genieos.Graph.create_edge(
        %{
          source_id: adr.id,
          target_id: skill.id,
          edge_type: :precondition,
          enforcement_active: false,
          metadata: %{"argument_name" => "ash_context", "argument_type" => "string"}
        },
        authorize?: false
      )

    {:ok, []} = Genieos.Graph.get_edges_for_skill(skill.id)

    # Accept the ADR — AcceptSideEffects calls set_enforcement_active_for_decision
    Genieos.Decisions.accept_adr(adr, actor: @senior)

    {:ok, edges} = Genieos.Graph.get_edges_for_skill(skill.id)
    assert length(edges) == 1
  end
end
