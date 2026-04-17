defmodule GenieosWeb.Slice11LiveTest do
  use GenieosWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Genieos.Decisions
  alias Genieos.Graph
  alias Genieos.Skills

  # ── Helpers ─────────────────────────────────────────────────────────────────

  @senior %Genieos.Agents.Agent{
    id: "seed-actor",
    external_id: "seed-actor",
    role: :senior_architect,
    status: :active
  }

  setup do
    # NIF is global state — reset before each test
    Genieos.Graph.Native.reset_graph()
    :ok
  end

  defp create_adr!(title \\ "Test Decision") do
    {:ok, adr} =
      Decisions.create_adr(
        %{
          title: title,
          decision_statement: "We will #{title}.",
          rationale: "Because it is the right approach.",
          author: "test"
        },
        authorize?: false
      )

    {:ok, adr} = Decisions.accept_adr(adr, actor: @senior)
    adr
  end

  defp create_skill!(name) do
    {:ok, skill} =
      Skills.create_skill(
        %{
          name: name,
          description: "Test skill #{name}",
          version: "1.0.0",
          risk: :safe,
          execution_type: :elixir,
          input_schema: %{"type" => "object", "properties" => %{}},
          execution_body: ":ok"
        },
        authorize?: false
      )

    {:ok, skill} = Skills.certify_skill(skill, actor: @senior)
    skill
  end

  defp create_edge!(adr_id, skill_id, edge_type) do
    {:ok, edge} =
      Graph.create_edge(
        %{
          source_id: adr_id,
          target_id: skill_id,
          edge_type: edge_type,
          enforcement_active: true,
          metadata: %{}
        },
        authorize?: false
      )

    edge
  end

  # ── ImpactQuery ──────────────────────────────────────────────────────────────

  describe "Genieos.Graph.ImpactQuery" do
    test "returns empty list when ADR has no edges" do
      adr = create_adr!()
      assert {:ok, []} = Genieos.Graph.ImpactQuery.run(adr.id)
    end

    test "returns enriched edges with skill name and status" do
      adr = create_adr!()
      skill = create_skill!("target_skill")
      create_edge!(adr.id, skill.id, :precondition)

      assert {:ok, [edge]} = Genieos.Graph.ImpactQuery.run(adr.id)
      assert edge.skill_id == skill.id
      assert edge.skill_name == "target_skill"
      assert edge.skill_status == :certified
      assert edge.edge_type == :precondition
      assert edge.enforcement_active == true
    end

    test "returns edges for multiple skills sorted by skill name" do
      adr = create_adr!()
      skill_z = create_skill!("zzz_skill")
      skill_a = create_skill!("aaa_skill")
      create_edge!(adr.id, skill_z.id, :audit)
      create_edge!(adr.id, skill_a.id, :precondition)

      assert {:ok, [first, second]} = Genieos.Graph.ImpactQuery.run(adr.id)
      assert first.skill_name == "aaa_skill"
      assert second.skill_name == "zzz_skill"
    end

    test "falls back to raw skill_id when skill not found in DB" do
      adr = create_adr!()
      phantom_skill_id = Ash.UUID.generate()

      # Insert edge directly into NIF without a DB record for the skill
      Genieos.Graph.Native.add_edge(%{
        id: Ash.UUID.generate(),
        source_id: adr.id,
        target_id: phantom_skill_id,
        edge_type: "precondition",
        enforcement_active: true,
        meta: "{}"
      })

      assert {:ok, [edge]} = Genieos.Graph.ImpactQuery.run(adr.id)
      assert edge.skill_id == phantom_skill_id
      assert edge.skill_name == phantom_skill_id
      assert edge.skill_status == :unknown
    end
  end

  # ── DecisionsLive.Show — ImpactGraph section ─────────────────────────────────

  describe "DecisionsLive.Show impact graph" do
    test "shows empty state when ADR has no governance edges", %{conn: conn} do
      adr = create_adr!("No edges ADR")

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")

      assert html =~ "Governed skills"
      assert html =~ "No governance edges yet"
    end

    test "renders one rect and one path per edge (3 edges of different types)", %{conn: conn} do
      adr = create_adr!("Three edge ADR")
      skill1 = create_skill!("deploy_migrations")
      skill2 = create_skill!("run_linter")
      skill3 = create_skill!("send_notification")

      create_edge!(adr.id, skill1.id, :precondition)
      create_edge!(adr.id, skill2.id, :audit)
      create_edge!(adr.id, skill3.id, :approval)

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")

      # All three skill names appear as SVG text nodes
      assert html =~ "deploy_migrations"
      assert html =~ "run_linter"
      assert html =~ "send_notification"

      # Each edge type has a distinct stroke color — all three must be present
      assert html =~ ~s(stroke="#ba7517")
      assert html =~ ~s(stroke="#185fa5")
      assert html =~ ~s(stroke="#a32d2d")

      # Correct number of skill <rect> elements in the SVG (rx="5" is the skill rect marker)
      rect_count = length(Regex.scan(~r/<rect[^>]+rx="5"/, html))
      assert rect_count == 3

      # Correct number of <path> edge elements
      path_count = length(Regex.scan(~r/<path[^>]+class="g-impact-edge"/, html))
      assert path_count == 3
    end

    test "renders skill name and status inside each skill node", %{conn: conn} do
      adr = create_adr!("Label check ADR")
      skill = create_skill!("check_health")
      create_edge!(adr.id, skill.id, :precondition)

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")

      assert html =~ "check_health"
      assert html =~ "certified"
    end

    test "each skill node links to /skills/:id", %{conn: conn} do
      adr = create_adr!("Link check ADR")
      skill = create_skill!("run_smoke_tests")
      create_edge!(adr.id, skill.id, :audit)

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")

      assert html =~ ~s(/skills/#{skill.id})
    end

    test "shows '+N more' text when ADR governs more than 8 skills", %{conn: conn} do
      adr = create_adr!("Overflow ADR")

      # Create 9 skills and edges — first 8 rendered, 1 overflow
      skills =
        for n <- 1..9 do
          s = create_skill!("skill_overflow_#{n}")
          create_edge!(adr.id, s.id, :audit)
          s
        end

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")

      # Exactly 8 rect elements rendered
      rect_count = length(Regex.scan(~r/<rect[^>]+rx="5"/, html))
      assert rect_count == 8

      # Overflow indicator text present
      assert html =~ "+ 1 more"

      # The 9th skill does NOT appear as a rect (but its name might appear in overflow text)
      # Check that at most 8 skill names appear as SVG text nodes by verifying rect count ≤ 8
      _ = skills
    end

    test "ADR circle uses green stroke when status is accepted", %{conn: conn} do
      adr = create_adr!("Accepted ADR for color check")
      skill = create_skill!("color_check_skill")
      create_edge!(adr.id, skill.id, :precondition)

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")

      # Accepted status → green stroke (#1a7f4b)
      assert html =~ ~s(stroke="#1a7f4b")
    end

    test "legend shows only edge types present in the graph", %{conn: conn} do
      adr = create_adr!("Legend check ADR")
      skill = create_skill!("legend_skill")
      create_edge!(adr.id, skill.id, :constraint)

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")

      # constraint legend item present
      assert html =~ "constraint"
      # precondition legend item NOT present (no precondition edge)
      refute html =~ "precondition"
    end
  end
end
