defmodule GenieosWeb.Slice14LiveTest do
  use GenieosWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Genieos.Decisions
  alias Genieos.Graph
  alias Genieos.Skills

  @senior %Genieos.Agents.Agent{
    id: "seed-actor",
    external_id: "seed-actor",
    role: :senior_architect,
    status: :active
  }

  setup do
    Genieos.Graph.Native.reset_graph()
    :ok
  end

  defp create_skill_with_arg_schema!(name, arg_name) do
    {:ok, skill} =
      Skills.create_skill(
        %{
          name: name,
          description: "Debugger test skill #{name}",
          version: "1.0.0",
          risk: :safe,
          execution_type: :elixir,
          input_schema: %{
            "type" => "object",
            "properties" => %{
              arg_name => %{"type" => "string", "description" => "Required arg"}
            },
            "required" => [arg_name]
          },
          execution_body: ":ok"
        },
        authorize?: false
      )

    {:ok, skill} = Skills.certify_skill(skill, actor: @senior)
    skill
  end

  defp create_adr!(title \\ "Governance Rule") do
    {:ok, adr} =
      Decisions.create_adr(
        %{
          title: title,
          decision_statement: "We will #{title}.",
          rationale: "Required for compliance.",
          author: "test"
        },
        authorize?: false
      )

    {:ok, adr} = Decisions.accept_adr(adr, actor: @senior)
    adr
  end

  defp create_precondition_edge!(adr_id, skill_id, arg_name) do
    {:ok, edge} =
      Graph.create_edge(
        %{
          source_id: adr_id,
          target_id: skill_id,
          edge_type: :precondition,
          enforcement_active: true,
          metadata: %{argument_name: arg_name}
        },
        authorize?: false
      )

    edge
  end

  # ── Mount and initial state ──────────────────────────────────────────────────

  describe "DebuggerLive mount" do
    test "renders the debugger page with empty state", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/debugger")

      assert html =~ "Governance Debugger"
      assert html =~ "Simulation inputs"
      assert html =~ "No simulation yet"
    end

    test "lists certified skills in the skill picker", %{conn: conn} do
      skill = create_skill_with_arg_schema!("list_check_skill", "check_arg")

      {:ok, _view, html} = live(conn, ~p"/debugger")

      assert html =~ "list_check_skill"
      assert html =~ skill.version
    end

    test "run button is disabled when no skill selected", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/debugger")

      assert html =~ "disabled"
      assert html =~ "Run simulation"
    end
  end

  # ── Skill selection ──────────────────────────────────────────────────────────

  describe "skill selection" do
    test "selecting a skill shows its metadata", %{conn: conn} do
      skill = create_skill_with_arg_schema!("meta_check_skill", "api_key")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      html = render_click(view, "select_skill", %{"skill_id" => skill.id})

      assert html =~ "meta_check_skill"
      assert html =~ "safe"
      assert html =~ "certified"
    end

    test "selecting a skill shows argument inputs from input_schema", %{conn: conn} do
      skill = create_skill_with_arg_schema!("arg_display_skill", "encryption_key")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      html = render_click(view, "select_skill", %{"skill_id" => skill.id})

      assert html =~ "encryption_key"
      assert html =~ "Arguments"
    end
  end

  # ── Governance trace — blocked outcome ───────────────────────────────────────

  describe "dry run: blocked by missing precondition argument" do
    test "shows blocked outcome when required argument is missing", %{conn: conn} do
      adr = create_adr!("PII Encryption Required")
      skill = create_skill_with_arg_schema!("encrypt_data", "encryption_key")
      create_precondition_edge!(adr.id, skill.id, "encryption_key")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      render_click(view, "select_skill", %{"skill_id" => skill.id})
      render_click(view, "run", %{})

      # Allow async Task to complete
      Process.sleep(200)
      html = render(view)

      assert html =~ "Blocked by governance"
      assert html =~ "encryption_key"
      assert html =~ "not provided"
      assert html =~ "failed"
    end

    test "shows block detail with ADR info when blocked", %{conn: conn} do
      adr = create_adr!("PII Encryption Required")
      skill = create_skill_with_arg_schema!("encrypt_data_v2", "encryption_key")
      create_precondition_edge!(adr.id, skill.id, "encryption_key")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      render_click(view, "select_skill", %{"skill_id" => skill.id})
      render_click(view, "run", %{})

      Process.sleep(200)
      html = render(view)

      assert html =~ adr.id
      assert html =~ "PII Encryption Required"
      assert html =~ "Required for compliance."
    end

    test "shows enforcement trace steps", %{conn: conn} do
      adr = create_adr!("Trace Steps ADR")
      skill = create_skill_with_arg_schema!("trace_skill", "required_arg")
      create_precondition_edge!(adr.id, skill.id, "required_arg")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      render_click(view, "select_skill", %{"skill_id" => skill.id})
      render_click(view, "run", %{})

      Process.sleep(200)
      html = render(view)

      assert html =~ "Enforcement trace"
      assert html =~ "passed"
    end
  end

  # ── Governance trace — would execute ─────────────────────────────────────────

  describe "dry run: would execute" do
    test "shows would-execute outcome when no governance edges exist", %{conn: conn} do
      skill = create_skill_with_arg_schema!("ungoverned_skill", "some_arg")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      render_click(view, "select_skill", %{"skill_id" => skill.id})
      render_click(view, "run", %{})

      Process.sleep(200)
      html = render(view)

      assert html =~ "Would execute"
      assert html =~ "All governance checks passed"
    end

    test "shows would-execute when required argument is provided", %{conn: conn} do
      adr = create_adr!("Arg Present ADR")
      skill = create_skill_with_arg_schema!("governed_skill", "api_token")
      create_precondition_edge!(adr.id, skill.id, "api_token")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      render_click(view, "select_skill", %{"skill_id" => skill.id})

      render_click(view, "update_argument", %{
        "_target" => ["arg_api_token"],
        "arg_api_token" => "tok_abc123"
      })

      render_click(view, "run", %{})

      Process.sleep(200)
      html = render(view)

      assert html =~ "Would execute"
    end
  end

  # ── Clear trace ───────────────────────────────────────────────────────────────

  describe "clear" do
    test "clear button removes the trace and shows empty state again", %{conn: conn} do
      skill = create_skill_with_arg_schema!("clearable_skill", "arg")

      {:ok, view, _html} = live(conn, ~p"/debugger")

      render_click(view, "select_skill", %{"skill_id" => skill.id})
      render_click(view, "run", %{})
      Process.sleep(200)

      html_with_trace = render(view)
      assert html_with_trace =~ "Would execute"

      html_cleared = render_click(view, "clear", %{})
      assert html_cleared =~ "No simulation yet"
    end
  end
end
