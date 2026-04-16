defmodule GenieosWeb.DecisionsLiveTest do
  use GenieosWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Genieos.Decisions

  # Helpers to create ADRs directly without actor authorization
  defp create_adr!(attrs) do
    defaults = %{
      title: "Test decision",
      decision_statement: "We will do this.",
      rationale: "Because it is the right approach.",
      author: "test-user"
    }

    {:ok, adr} = Decisions.create_adr(Map.merge(defaults, attrs), authorize?: false)
    adr
  end

  defp accept_adr!(adr) do
    {:ok, accepted} = Decisions.accept_adr(adr, authorize?: false)
    accepted
  end

  describe "Index" do
    test "renders decision list page", %{conn: conn} do
      adr = create_adr!(%{title: "Use Ash for all data access"})

      {:ok, _view, html} = live(conn, ~p"/decisions")
      assert html =~ "Decision Registry"
      assert html =~ adr.title
    end

    test "shows status badges", %{conn: conn} do
      proposed = create_adr!(%{title: "Proposed ADR"})
      accepted = create_adr!(%{title: "Accepted ADR"}) |> accept_adr!()

      {:ok, _view, html} = live(conn, ~p"/decisions")
      assert html =~ proposed.title
      assert html =~ accepted.title
      assert html =~ "Proposed"
      assert html =~ "Accepted"
    end

    test "filter pills narrow the list", %{conn: conn} do
      create_adr!(%{title: "Accepted ADR"}) |> accept_adr!()
      create_adr!(%{title: "Proposed ADR"})

      {:ok, view, _html} = live(conn, ~p"/decisions")

      html =
        view |> element("[phx-click='filter'][phx-value-status='accepted']") |> render_click()

      assert html =~ "Accepted ADR"
      refute html =~ "Proposed ADR"
    end

    test "filter 'all' shows everything", %{conn: conn} do
      create_adr!(%{title: "Accepted ADR"}) |> accept_adr!()
      create_adr!(%{title: "Proposed ADR"})

      {:ok, view, _html} = live(conn, ~p"/decisions")

      # First filter to accepted, then back to all
      view |> element("[phx-click='filter'][phx-value-status='accepted']") |> render_click()
      html = view |> element("[phx-click='filter'][phx-value-status='all']") |> render_click()

      assert html =~ "Accepted ADR"
      assert html =~ "Proposed ADR"
    end

    test "new decision button links to /decisions/new", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/decisions")
      assert html =~ ~p"/decisions/new"
    end
  end

  describe "Show" do
    test "renders decision detail page", %{conn: conn} do
      adr =
        create_adr!(%{
          title: "Use Ash framework",
          decision_statement: "We will use Ash.",
          rationale: "It provides a clean API.",
          author: "alice"
        })

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")
      assert html =~ adr.title
      assert html =~ "We will use Ash."
      assert html =~ "It provides a clean API."
      assert html =~ "alice"
    end

    test "shows breadcrumb back to decisions", %{conn: conn} do
      adr = create_adr!(%{title: "Some decision"})

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")
      assert html =~ "Decisions"
      assert html =~ ~p"/decisions"
    end

    test "accept button is shown for proposed ADRs", %{conn: conn} do
      adr = create_adr!(%{title: "Proposed ADR"})

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")
      assert html =~ "Accept"
    end

    test "accept action changes status to accepted", %{conn: conn} do
      adr = create_adr!(%{title: "Will accept this"})

      {:ok, view, _html} = live(conn, ~p"/decisions/#{adr.id}")

      html = view |> element("button[phx-click='accept']") |> render_click()
      assert html =~ "Accepted"
    end

    test "shows locked banner for locked ADRs", %{conn: conn} do
      adr = create_adr!(%{title: "Locked ADR", locked: true})

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}")
      assert html =~ "locked"
    end

    test "redirects to decisions list for unknown id", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/decisions"}}} =
               live(conn, ~p"/decisions/00000000-0000-0000-0000-000000000000")
    end
  end

  describe "New" do
    test "renders the multi-step form", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/decisions/new")
      assert html =~ "New architectural decision"
      assert html =~ "Basics"
    end

    test "step 1 requires title and author", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/decisions/new")

      html =
        view
        |> form("form", %{"title" => "", "author" => ""})
        |> render_submit()

      assert html =~ "Title is required"
      assert html =~ "Author is required"
    end

    test "continues to step 2 with valid basics", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/decisions/new")

      html =
        view
        |> form("form", %{"title" => "Use Ash", "author" => "alice"})
        |> render_submit()

      assert html =~ "Decision &amp; rationale"
    end

    test "back button returns to previous step", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/decisions/new")

      # Go to step 2
      view
      |> form("form", %{"title" => "Use Ash", "author" => "alice"})
      |> render_submit()

      # Go back
      html = view |> element("button[phx-click='back']") |> render_click()
      assert html =~ "Basics"
    end

    test "tags can be added and removed", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/decisions/new")

      # Add a tag via keydown event
      render_keydown(view, "add_tag", %{"value" => "data-layer"})
      html = render(view)
      assert html =~ "data-layer"

      # Remove it
      html =
        view
        |> element("button[phx-click='remove_tag'][phx-value-tag='data-layer']")
        |> render_click()

      refute html =~ "data-layer"
    end
  end

  describe "Edit" do
    test "renders the edit form pre-filled", %{conn: conn} do
      adr = create_adr!(%{title: "Edit me", author: "bob", rationale: "Some rationale"})

      {:ok, _view, html} = live(conn, ~p"/decisions/#{adr.id}/edit")
      assert html =~ "Edit decision"
      assert html =~ "Edit me"
      assert html =~ "bob"
    end

    test "redirects locked ADRs back to show", %{conn: conn} do
      adr = create_adr!(%{title: "Locked ADR", locked: true})

      assert {:error, {:live_redirect, %{to: path}}} = live(conn, ~p"/decisions/#{adr.id}/edit")
      assert path == ~p"/decisions/#{adr.id}"
    end

    test "saves updates and persists changes", %{conn: conn} do
      adr =
        create_adr!(%{
          title: "Old title",
          author: "alice",
          decision_statement: "Old.",
          rationale: "Old."
        })

      {:ok, view, _html} = live(conn, ~p"/decisions/#{adr.id}/edit")

      view
      |> form("form", %{
        "title" => "New title",
        "decision_statement" => "New decision.",
        "rationale" => "New rationale."
      })
      |> render_submit()

      # Verify the redirect happened (push_navigate to show page)
      assert_redirect(view, ~p"/decisions/#{adr.id}")
    end

    test "shows validation errors when required fields missing", %{conn: conn} do
      adr =
        create_adr!(%{
          title: "Some ADR",
          author: "alice",
          decision_statement: "D.",
          rationale: "R."
        })

      {:ok, view, _html} = live(conn, ~p"/decisions/#{adr.id}/edit")

      html =
        view
        |> form("form", %{
          "title" => "",
          "author" => "",
          "decision_statement" => "",
          "rationale" => ""
        })
        |> render_submit()

      assert html =~ "Title is required"
    end
  end
end
