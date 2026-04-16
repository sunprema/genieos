defmodule GenieosWeb.SkillsLiveTest do
  use GenieosWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Genieos.Skills
  alias Genieos.Decisions
  alias Genieos.Graph

  # ── Helpers ─────────────────────────────────────────────────────────────────

  defp create_skill!(attrs \\ %{}) do
    defaults = %{
      name: "run_migrations",
      description: "Runs pending database migrations.",
      version: "1.0.0",
      risk: :safe,
      execution_type: :elixir,
      input_schema: %{"type" => "object", "properties" => %{"context" => %{"type" => "string"}}},
      execution_body: ":ok"
    }

    {:ok, skill} = Skills.create_skill(Map.merge(defaults, attrs), authorize?: false)
    skill
  end

  defp certify_skill!(skill) do
    {:ok, certified} = Skills.certify_skill(skill, authorize?: false)
    certified
  end

  defp create_adr!(attrs \\ %{}) do
    defaults = %{
      title: "Use Ash for data access",
      decision_statement: "We will use Ash.",
      rationale: "It provides consistent policy enforcement.",
      author: "test-user"
    }

    {:ok, adr} = Decisions.create_adr(Map.merge(defaults, attrs), authorize?: false)
    adr
  end

  defp accept_adr!(adr) do
    {:ok, accepted} = Decisions.accept_adr(adr, authorize?: false)
    accepted
  end

  defp create_edge!(source_id, target_id, edge_type, metadata \\ %{}) do
    {:ok, edge} =
      Graph.create_edge(
        %{
          source_id: source_id,
          target_id: target_id,
          edge_type: edge_type,
          enforcement_active: false,
          metadata: metadata,
          created_by: "test"
        },
        authorize?: false
      )

    edge
  end

  # ── Index ───────────────────────────────────────────────────────────────────

  describe "Index" do
    test "renders skill library page", %{conn: conn} do
      skill = create_skill!(%{name: "deploy_staging"})

      {:ok, _view, html} = live(conn, ~p"/skills")
      assert html =~ "Skill Library"
      assert html =~ skill.name
    end

    test "shows skill cards with badges", %{conn: conn} do
      skill = create_skill!(%{name: "run_tests", risk: :safe})
      certify_skill!(skill)

      {:ok, _view, html} = live(conn, ~p"/skills")
      assert html =~ "run_tests"
      assert html =~ "Certified"
      assert html =~ "Safe"
    end

    test "filter pills narrow by status", %{conn: conn} do
      pending = create_skill!(%{name: "pending_skill"})
      certified_skill = create_skill!(%{name: "certified_skill"}) |> certify_skill!()

      {:ok, view, _html} = live(conn, ~p"/skills")

      html =
        view |> element("[phx-click='filter'][phx-value-status='certified']") |> render_click()

      assert html =~ certified_skill.name
      refute html =~ pending.name
    end

    test "filter 'all' shows everything", %{conn: conn} do
      pending = create_skill!(%{name: "pending_one"})
      certified_skill = create_skill!(%{name: "certified_one"}) |> certify_skill!()

      {:ok, view, _html} = live(conn, ~p"/skills")

      view |> element("[phx-click='filter'][phx-value-status='certified']") |> render_click()
      html = view |> element("[phx-click='filter'][phx-value-status='all']") |> render_click()

      assert html =~ pending.name
      assert html =~ certified_skill.name
    end

    test "new skill link navigates to /skills/new", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills")
      assert has_element?(view, "a[href='/skills/new']")
    end

    test "empty state message when no skills match filter", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills")

      html =
        view |> element("[phx-click='filter'][phx-value-status='rejected']") |> render_click()

      assert html =~ "No skills match the current filter."
    end
  end

  # ── Show ─────────────────────────────────────────────────────────────────────

  describe "Show" do
    test "renders skill detail page", %{conn: conn} do
      skill = create_skill!(%{name: "build_docker_image", description: "Builds a Docker image."})

      {:ok, _view, html} = live(conn, ~p"/skills/#{skill.id}")
      assert html =~ "build_docker_image"
      assert html =~ "Builds a Docker image."
    end

    test "shows certify button for pending skill", %{conn: conn} do
      skill = create_skill!(%{name: "pending_certify"})

      {:ok, _view, html} = live(conn, ~p"/skills/#{skill.id}")
      assert html =~ "Certify"
    end

    test "certify action transitions skill to certified", %{conn: conn} do
      skill = create_skill!(%{name: "certify_me"})

      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      html = view |> element("[phx-click='certify']") |> render_click()
      assert html =~ "Certified"
    end

    test "reject form appears on show_reject_form click", %{conn: conn} do
      skill = create_skill!(%{name: "rejectable_skill"})

      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      html = view |> element("[phx-click='show_reject_form']") |> render_click()
      assert html =~ "Rejection reason"
    end

    test "reject requires non-empty reason", %{conn: conn} do
      skill = create_skill!(%{name: "reject_empty_reason"})

      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      view |> element("[phx-click='show_reject_form']") |> render_click()

      html = view |> element("[phx-click='reject']") |> render_click()
      assert html =~ "Rejection reason is required"
    end

    test "redirects to /skills for unknown id", %{conn: conn} do
      fake_id = Ash.UUID.generate()

      assert {:error, {:live_redirect, %{to: "/skills"}}} =
               live(conn, ~p"/skills/#{fake_id}")
    end

    test "shows governance edges panel", %{conn: conn} do
      skill = create_skill!(%{name: "governed_skill"})
      adr = create_adr!(%{title: "PII Encryption Policy"}) |> accept_adr!()
      create_edge!(adr.id, skill.id, :precondition, %{"argument_name" => "key"})

      {:ok, _view, html} = live(conn, ~p"/skills/#{skill.id}")
      assert html =~ "Governance rules"
      assert html =~ "Precondition"
    end

    test "shows no governance rules empty state", %{conn: conn} do
      skill = create_skill!(%{name: "ungoverned_skill"})

      {:ok, _view, html} = live(conn, ~p"/skills/#{skill.id}")
      assert html =~ "No governance rules"
    end

    test "shows Add rule button", %{conn: conn} do
      skill = create_skill!(%{name: "add_rule_skill"})

      {:ok, _view, html} = live(conn, ~p"/skills/#{skill.id}")
      assert html =~ "Add rule"
    end
  end

  # ── Governance edge modal ─────────────────────────────────────────────────

  describe "EdgeModal" do
    setup do
      skill =
        create_skill!(%{
          name: "schema_skill",
          input_schema: %{
            "type" => "object",
            "properties" => %{
              "encryption_key" => %{"type" => "string"},
              "env" => %{"type" => "string"}
            }
          }
        })

      adr = create_adr!(%{title: "Encryption Required"}) |> accept_adr!()
      {:ok, skill: skill, adr: adr}
    end

    test "modal opens on Add rule click", %{conn: conn, skill: skill} do
      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      html = view |> element("[phx-click='open_modal']") |> render_click()
      assert html =~ "Add governance rule"
    end

    test "modal shows accepted ADRs in step 1", %{conn: conn, skill: skill, adr: adr} do
      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      html = view |> element("[phx-click='open_modal']") |> render_click()
      assert html =~ adr.title
    end

    test "step 1 requires ADR selection", %{conn: conn, skill: skill} do
      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      view |> element("[phx-click='open_modal']") |> render_click()

      html =
        view
        |> element("[phx-click='next_step'][phx-target]")
        |> render_click()

      assert html =~ "Select a source ADR"
    end

    test "modal progresses through all 3 steps for precondition edge", %{
      conn: conn,
      skill: skill,
      adr: adr
    } do
      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      view |> element("[phx-click='open_modal']") |> render_click()

      # Step 1: select ADR
      view
      |> element("[phx-click='select_adr'][phx-value-id='#{adr.id}']")
      |> render_click()

      view |> element("[phx-click='next_step'][phx-target]") |> render_click()

      # Step 2: select edge type
      html = render(view)
      assert html =~ "Precondition"
      assert html =~ "Constraint"

      view
      |> element("[phx-click='select_edge_type'][phx-value-type='precondition']")
      |> render_click()

      view |> element("[phx-click='next_step'][phx-target]") |> render_click()

      # Step 3: configure
      html = render(view)
      assert html =~ "Argument name"
    end

    test "cancel closes the modal", %{conn: conn, skill: skill} do
      {:ok, view, _html} = live(conn, ~p"/skills/#{skill.id}")
      view |> element("[phx-click='open_modal']") |> render_click()

      assert render(view) =~ "Add governance rule"

      view |> element("button.g-modal-close") |> render_click()

      refute render(view) =~ "Add governance rule"
    end
  end

  # ── EdgeRow ───────────────────────────────────────────────────────────────

  describe "EdgeRow" do
    setup do
      skill = create_skill!(%{name: "edge_skill"})
      adr = create_adr!(%{title: "Governance ADR"}) |> accept_adr!()
      edge = create_edge!(adr.id, skill.id, :audit, %{"fields" => ["env"]})
      {:ok, skill: skill, adr: adr, edge: edge}
    end

    test "enforcement toggle appears on skill show page", %{conn: conn, skill: skill} do
      {:ok, _view, html} = live(conn, ~p"/skills/#{skill.id}")
      assert html =~ "g-toggle"
    end

    test "delete edge removes it from the list", %{conn: conn, skill: skill} do
      {:ok, view, html} = live(conn, ~p"/skills/#{skill.id}")
      assert html =~ "Audit"

      view
      |> element("[phx-click='delete_edge'][phx-target]")
      |> render_click()

      html = render(view)
      assert html =~ "No governance rules"
    end
  end

  # ── New skill form ─────────────────────────────────────────────────────────

  describe "New" do
    test "renders step 1 basics form", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/skills/new")
      assert html =~ "New skill"
      assert html =~ "Basic information"
    end

    test "step 1 validates name is required", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills/new")

      html =
        render_submit(view, "continue", %{"name" => "", "description" => "", "version" => ""})

      assert html =~ "Name is required"
    end

    test "step 1 validates snake_case name", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills/new")

      html =
        render_submit(view, "continue", %{
          "name" => "BadName",
          "description" => "desc",
          "version" => "1.0.0"
        })

      assert html =~ "snake_case"
    end

    test "step 1 validates version format", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills/new")

      html =
        render_submit(view, "continue", %{
          "name" => "good_name",
          "description" => "desc",
          "version" => "bad-version"
        })

      assert html =~ "semver"
    end

    test "step 1 continues to step 2 with valid input", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills/new")

      html =
        render_submit(view, "continue", %{
          "name" => "deploy_staging",
          "description" => "Deploys to staging.",
          "version" => "1.0.0"
        })

      assert html =~ "Input schema"
    end

    test "step 3 validates execution body required", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills/new")

      # Step 1
      render_submit(view, "continue", %{
        "name" => "test_skill",
        "description" => "A test skill.",
        "version" => "1.0.0"
      })

      # Step 2
      render_submit(view, "continue", %{
        "input_schema" => "{\"type\": \"object\", \"properties\": {}}"
      })

      # Step 3 with empty body
      html =
        render_submit(view, "continue", %{"execution_body" => "", "execution_type" => "elixir"})

      assert html =~ "Execution body is required"
    end

    test "complete form creates skill and redirects to show", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills/new")

      # Step 1
      render_submit(view, "continue", %{
        "name" => "submit_review_skill",
        "description" => "A skill for testing submission.",
        "version" => "2.0.0"
      })

      # Step 2
      render_submit(view, "continue", %{
        "input_schema" => "{\"type\": \"object\", \"properties\": {}}"
      })

      # Step 3
      render_submit(view, "continue", %{
        "execution_body" => ":ok",
        "execution_type" => "elixir",
        "timeout_ms" => "30000"
      })

      # Step 4 — submit and check redirect to skill show page
      render_submit(view, "submit", %{})
      {redirect_path, _flash} = assert_redirect(view)
      assert String.starts_with?(redirect_path, "/skills/")
    end

    test "back button decrements step", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/skills/new")

      # Advance to step 2
      render_submit(view, "continue", %{
        "name" => "back_test_skill",
        "description" => "Test back button.",
        "version" => "1.0.0"
      })

      html = render(view)
      assert html =~ "Input schema"

      # Go back
      html = view |> element("[phx-click='back']") |> render_click()
      assert html =~ "Basic information"
    end
  end
end
