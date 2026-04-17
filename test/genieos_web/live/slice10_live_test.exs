defmodule GenieosWeb.Slice10LiveTest do
  use GenieosWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Genieos.Agents
  alias Genieos.Audit
  alias Genieos.MCP

  # ── Helpers ─────────────────────────────────────────────────────────────────

  defp create_agent!(attrs \\ %{}) do
    defaults = %{
      external_id: "agent-#{System.unique_integer([:positive])}",
      role: :junior_patcher
    }

    {:ok, agent} = Agents.create_agent(Map.merge(defaults, attrs), authorize?: false)
    agent
  end

  defp create_audit_entry!(agent_id, attrs \\ %{}) do
    defaults = %{
      agent_id: agent_id,
      action: :execute,
      target_id: Ash.UUID.generate(),
      target_type: :skill,
      outcome: :success,
      governed_by: []
    }

    {:ok, entry} = Audit.log(Map.merge(defaults, attrs))
    entry
  end

  defp create_approval_request!() do
    {:ok, req} =
      MCP.create_approval_request(
        %{
          agent_id: "agent-test",
          skill_id: Ash.UUID.generate(),
          adr_id: Ash.UUID.generate(),
          arguments: %{},
          context: %{"environment" => "production"},
          approver_roles: ["devops"],
          expires_at: DateTime.add(DateTime.utc_now(), 600, :second)
        },
        authorize?: false
      )

    req
  end

  # ── Agents Index ─────────────────────────────────────────────────────────────

  describe "AgentsLive.Index" do
    test "renders agents page with empty state", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/agents")
      assert html =~ "Agents"
    end

    test "shows agent rows", %{conn: conn} do
      agent = create_agent!(%{external_id: "cursor-agent-001", role: :junior_patcher})

      {:ok, _view, html} = live(conn, ~p"/agents")
      assert html =~ agent.external_id
      assert html =~ "Junior patcher"
    end

    test "shows status dot for each agent", %{conn: conn} do
      create_agent!(%{external_id: "idle-agent", role: :devops})

      {:ok, _view, html} = live(conn, ~p"/agents")
      assert html =~ "g-status-dot"
    end
  end

  # ── SlideOver ────────────────────────────────────────────────────────────────

  describe "AgentsLive.SlideOver" do
    test "opens slide-over on row click", %{conn: conn} do
      agent = create_agent!(%{external_id: "slide-agent"})

      {:ok, view, _html} = live(conn, ~p"/agents")

      html =
        view
        |> element("[phx-click='open_slide_over'][phx-value-id='#{agent.id}']")
        |> render_click()

      assert html =~ "slide-agent"
    end

    test "shows agent audit history in slide-over", %{conn: conn} do
      agent = create_agent!(%{external_id: "audit-agent"})
      create_audit_entry!(agent.id, %{action: :execute, outcome: :denied})

      {:ok, view, _html} = live(conn, ~p"/agents")

      html =
        view
        |> element("[phx-click='open_slide_over'][phx-value-id='#{agent.id}']")
        |> render_click()

      assert html =~ "Denied"
    end

    test "closes slide-over on backdrop click", %{conn: conn} do
      agent = create_agent!(%{external_id: "close-agent"})

      {:ok, view, _html} = live(conn, ~p"/agents")

      view
      |> element("[phx-click='open_slide_over'][phx-value-id='#{agent.id}']")
      |> render_click()

      assert render(view) =~ "close-agent"

      view |> element(".g-slide-over-backdrop") |> render_click()
      refute render(view) =~ "g-slide-over-backdrop"
    end

    test "block form appears on block agent click", %{conn: conn} do
      agent = create_agent!(%{external_id: "blockable-agent"})

      {:ok, view, _html} = live(conn, ~p"/agents")

      view
      |> element("[phx-click='open_slide_over'][phx-value-id='#{agent.id}']")
      |> render_click()

      html = view |> element("[phx-click='show_block_form'][phx-target]") |> render_click()
      assert html =~ "Block reason"
    end

    test "block requires non-empty reason", %{conn: conn} do
      agent = create_agent!(%{external_id: "block-reason-agent"})

      {:ok, view, _html} = live(conn, ~p"/agents")

      view
      |> element("[phx-click='open_slide_over'][phx-value-id='#{agent.id}']")
      |> render_click()

      view |> element("[phx-click='show_block_form'][phx-target]") |> render_click()

      view |> element("[phx-click='block_agent'][phx-target]") |> render_click()
      html = render(view)
      assert html =~ "Block reason is required"
    end
  end

  # ── Audit Log ────────────────────────────────────────────────────────────────

  describe "AuditLive.Index" do
    test "renders audit log page", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/audit")
      assert html =~ "Audit Log"
    end

    test "shows audit entries", %{conn: conn} do
      agent = create_agent!(%{external_id: "audit-log-agent"})
      create_audit_entry!(agent.id, %{outcome: :flagged})

      {:ok, _view, html} = live(conn, ~p"/audit")
      assert html =~ "Flagged"
    end

    test "filters by outcome via URL params", %{conn: conn} do
      agent = create_agent!(%{external_id: "filter-agent"})
      create_audit_entry!(agent.id, %{outcome: :success})
      create_audit_entry!(agent.id, %{outcome: :denied})

      {:ok, _view, html} = live(conn, ~p"/audit?outcome=denied")
      assert html =~ "Denied"
      refute html =~ ~r/g-badge-success.*Success/s
    end

    test "filter change patches URL", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/audit")

      view
      |> element("select[name='outcome']")
      |> render_change(%{"outcome" => "flagged"})

      assert_patch(view, ~p"/audit?outcome=flagged")
    end

    test "clear filters resets to defaults", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/audit?outcome=denied")

      view |> element("[phx-click='clear_filters']") |> render_click()
      assert_patch(view, ~p"/audit")
    end

    test "empty state shown when no entries", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/audit?outcome=ignored")
      assert html =~ "No audit entries match"
    end
  end

  # ── Settings ─────────────────────────────────────────────────────────────────

  describe "SettingsLive" do
    test "renders settings page with MCP section by default", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/settings")
      assert html =~ "Settings"
      assert html =~ "MCP server"
    end

    test "shows MCP config snippet", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/settings")
      assert html =~ "mcpServers"
      assert html =~ "genieos"
    end

    test "navigating to embedding section shows embedding content", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/settings")

      view
      |> element("[phx-click='set_section'][phx-value-section='embedding']")
      |> render_click()

      assert_patch(view, ~p"/settings?section=embedding")

      html = render(view)
      assert html =~ "Embedding model"
      assert html =~ "openai"
    end

    test "navigating to roles section shows role table", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/settings")

      view |> element("[phx-click='set_section'][phx-value-section='roles']") |> render_click()

      html = render(view)
      assert html =~ "Agent roles"
      assert html =~ "junior_patcher"
      assert html =~ "devops"
    end

    test "section URL param selects correct section", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/settings?section=roles")
      assert html =~ "junior_patcher"
    end
  end

  # ── Approvals ────────────────────────────────────────────────────────────────

  describe "ApprovalsLive" do
    test "renders approvals page with empty state", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/approvals")
      assert html =~ "Pending Approvals"
      assert html =~ "No pending approvals"
    end

    test "shows pending approval requests", %{conn: conn} do
      req = create_approval_request!()

      {:ok, _view, html} = live(conn, ~p"/approvals")
      assert html =~ req.agent_id
    end

    test "approve button resolves the request", %{conn: conn} do
      req = create_approval_request!()

      {:ok, view, _html} = live(conn, ~p"/approvals")
      assert render(view) =~ req.agent_id

      view |> element("[phx-click='approve'][phx-value-id='#{req.id}']") |> render_click()
      refute render(view) =~ req.agent_id
    end

    test "reject button resolves the request", %{conn: conn} do
      req = create_approval_request!()

      {:ok, view, _html} = live(conn, ~p"/approvals")
      assert render(view) =~ req.agent_id

      view |> element("[phx-click='reject'][phx-value-id='#{req.id}']") |> render_click()
      refute render(view) =~ req.agent_id
    end
  end

  # ── Approval bar ─────────────────────────────────────────────────────────────

  describe "ApprovalBar" do
    test "approval bar visible when pending approvals exist", %{conn: conn} do
      create_approval_request!()

      {:ok, _view, html} = live(conn, ~p"/dashboard")
      assert html =~ "g-approval-bar"
      assert html =~ "Review now"
    end

    test "approval bar hidden when no pending approvals", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/dashboard")
      refute html =~ "g-approval-bar"
    end
  end
end
