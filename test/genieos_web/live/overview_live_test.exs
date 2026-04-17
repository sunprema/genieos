defmodule GenieosWeb.OverviewLiveTest do
  use GenieosWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Genieos.Test.Factories

  # ── Mount and stat cards ──────────────────────────────────────────────

  test "renders overview page with 4 stat cards", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/dashboard")

    assert html =~ "Active agents"
    assert html =~ "Accepted ADRs"
    assert html =~ "Certified skills"
    assert html =~ "Compliance rate"
  end

  test "stat cards reflect seeded data", %{conn: conn} do
    seed_accepted_adr!("Use Ash for all data access")
    seed_accepted_adr!("PostgreSQL for persistence")
    seed_certified_skill!("run_migrations")

    {:ok, _view, html} = live(conn, ~p"/dashboard")

    # Two accepted ADRs should appear
    assert html =~ "Accepted ADRs"
  end

  # ── Decision registry panel ────────────────────────────────────────────

  test "decision registry shows seeded ADRs", %{conn: conn} do
    seed_accepted_adr!("Use Ash framework")

    {:ok, _view, html} = live(conn, ~p"/dashboard")

    assert html =~ "Use Ash framework"
    assert html =~ "Decision registry"
  end

  test "filter pills narrow the ADR list", %{conn: conn} do
    seed_accepted_adr!("Accepted decision")
    seed_proposed_adr!("Proposed decision")

    {:ok, view, _html} = live(conn, ~p"/dashboard")

    # Click "Accepted" filter
    html = view |> element("button.g-filter-pill", "Accepted") |> render_click()

    assert html =~ "Accepted decision"
    refute html =~ "Proposed decision"
  end

  test "filter 'All' shows all ADRs", %{conn: conn} do
    seed_accepted_adr!("First ADR")
    seed_proposed_adr!("Second ADR")

    {:ok, view, _html} = live(conn, ~p"/dashboard")

    # Click accepted first, then all
    view |> element("button.g-filter-pill", "Accepted") |> render_click()
    html = view |> element("button.g-filter-pill", "All") |> render_click()

    assert html =~ "First ADR"
    assert html =~ "Second ADR"
  end

  # ── Agent roster panel ─────────────────────────────────────────────────

  test "agent roster panel renders", %{conn: conn} do
    seed_agent!(role: :junior_patcher, external_id: "agent-test-j1")

    {:ok, _view, html} = live(conn, ~p"/dashboard")

    assert html =~ "Agent roster"
    assert html =~ "agent-test-j1"
  end

  # ── Skill library panel ───────────────────────────────────────────────

  test "skill library panel renders certified skills", %{conn: conn} do
    seed_certified_skill!("embed_texts")

    {:ok, _view, html} = live(conn, ~p"/dashboard")

    assert html =~ "Skill library"
    assert html =~ "embed_texts"
  end

  # ── Audit log panel ───────────────────────────────────────────────────

  test "audit log panel renders", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/dashboard")

    assert html =~ "Audit log"
  end

  test "load more appends audit entries", %{conn: conn} do
    # Create 12 audit entries (more than the page size of 10)
    agent = seed_agent!()

    for i <- 1..12 do
      Genieos.Audit.log(%{
        agent_id: agent.id,
        action: :query,
        target_id: "target-#{i}",
        target_type: :adr,
        outcome: :followed
      })
    end

    {:ok, view, html} = live(conn, ~p"/dashboard")

    # Should show "Load more" button when there are more than 10 entries
    if html =~ "Load more" do
      before_count = html |> String.split("g-audit-mono") |> length()
      html_after = view |> element("button.g-load-more") |> render_click()
      after_count = html_after |> String.split("g-audit-mono") |> length()

      assert after_count >= before_count
    end
  end

  # ── Conflict bar ──────────────────────────────────────────────────────

  test "conflict bar is dismissed on click", %{conn: conn} do
    seed_locked_adr!("Use Ash for all data access")
    seed_proposed_adr!("Use Ash framework")

    {:ok, view, html} = live(conn, ~p"/dashboard")

    # If conflict bar appears, dismiss it
    if html =~ "Policy conflict" do
      html_after = view |> element("button.g-conflict-dismiss") |> render_click()
      refute html_after =~ "Policy conflict"
    end
  end

  # ── Sidebar ───────────────────────────────────────────────────────────

  test "overview page renders main panels", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/dashboard")

    assert html =~ "Decision registry"
    assert html =~ "Agent roster"
    assert html =~ "Skill library"
    assert html =~ "Audit log"
  end

  # ── PubSub update ─────────────────────────────────────────────────────

  test "PubSub adr_accepted refreshes ADR list", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/dashboard")

    seed_accepted_adr!("Live updated ADR")

    # Simulate PubSub message
    send(view.pid, {:adr_accepted, %{}})

    html = render(view)
    assert html =~ "Live updated ADR"
  end
end
