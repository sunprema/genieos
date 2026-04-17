defmodule GenieosWeb.AuditLive.Index do
  use GenieosWeb, :live_view

  alias Genieos.Agents

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "audit:new")
    end

    agents = Agents.list_agents!(authorize?: false)

    socket =
      socket
      |> assign(:current_scope, %{page: :audit})
      |> assign(:agents, agents)
      |> assign(:filters, default_filters())
      |> assign(:no_entries, true)
      |> stream(:audit_entries, [])

    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = parse_filters(params)
    entries = load_entries(filters)

    {:noreply,
     socket
     |> assign(:filters, filters)
     |> assign(:no_entries, entries == [])
     |> stream(:audit_entries, entries, reset: true)}
  end

  @impl true
  def handle_event("filter", params, socket) do
    filters = Map.merge(socket.assigns.filters, sanitize_filter_params(params))
    push_patch_with_filters(socket, filters)
  end

  def handle_event("clear_filters", _params, socket) do
    push_patch_with_filters(socket, default_filters())
  end

  @impl true
  def handle_info(_msg, socket) do
    entries = load_entries(socket.assigns.filters)

    {:noreply,
     socket
     |> assign(:no_entries, entries == [])
     |> stream(:audit_entries, entries, reset: true)}
  end

  # --- private helpers ---

  defp default_filters do
    %{
      "agent_id" => "all",
      "action" => "all",
      "outcome" => "all",
      "from" => "",
      "to" => ""
    }
  end

  defp parse_filters(params) do
    Map.merge(
      default_filters(),
      Map.take(params, ["agent_id", "action", "outcome", "from", "to"])
    )
  end

  defp sanitize_filter_params(params) do
    Map.take(params, ["agent_id", "action", "outcome", "from", "to"])
  end

  defp push_patch_with_filters(socket, filters) do
    active = Enum.reject(filters, fn {_, v} -> v == "" || v == "all" end)
    {:noreply, push_patch(socket, to: ~p"/audit?#{active}")}
  end

  defp load_entries(filters) do
    require Ash.Query

    query =
      Genieos.Audit.Entry
      |> Ash.Query.sort(inserted_at: :desc)
      |> Ash.Query.limit(200)

    query =
      if filters["agent_id"] && filters["agent_id"] != "all" do
        Ash.Query.filter(query, agent_id == ^filters["agent_id"])
      else
        query
      end

    query =
      if filters["action"] && filters["action"] != "all" do
        action_atom = String.to_existing_atom(filters["action"])
        Ash.Query.filter(query, action == ^action_atom)
      else
        query
      end

    query =
      if filters["outcome"] && filters["outcome"] != "all" do
        outcome_atom = String.to_existing_atom(filters["outcome"])
        Ash.Query.filter(query, outcome == ^outcome_atom)
      else
        query
      end

    query =
      if filters["from"] && filters["from"] != "" do
        case Date.from_iso8601(filters["from"]) do
          {:ok, date} ->
            dt = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
            Ash.Query.filter(query, inserted_at >= ^dt)

          _ ->
            query
        end
      else
        query
      end

    query =
      if filters["to"] && filters["to"] != "" do
        case Date.from_iso8601(filters["to"]) do
          {:ok, date} ->
            dt = DateTime.new!(date, ~T[23:59:59], "Etc/UTC")
            Ash.Query.filter(query, inserted_at <= ^dt)

          _ ->
            query
        end
      else
        query
      end

    Ash.read!(query, authorize?: false)
  end

  defp outcome_label(:success), do: "Success"
  defp outcome_label(:followed), do: "Followed"
  defp outcome_label(:flagged), do: "Flagged"
  defp outcome_label(:denied), do: "Denied"
  defp outcome_label(:ignored), do: "Ignored"
  defp outcome_label(o), do: to_string(o)

  defp action_label(:query), do: "Query"
  defp action_label(:execute), do: "Execute"
  defp action_label(:propose), do: "Propose"
  defp action_label(a), do: to_string(a)

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-topbar">
      <span class="g-topbar-title">Audit Log</span>
    </div>
    <div class="g-body">
      <div class="g-page-header">
        <div>
          <div class="g-page-sub">All agent actions and governance outcomes</div>
        </div>
      </div>

      <div class="g-toolbar g-audit-toolbar">
        <div class="g-audit-filters">
          <select
            class="g-select g-select-sm"
            phx-change="filter"
            name="agent_id"
            value={@filters["agent_id"]}
          >
            <option value="all">All agents</option>
            <option
              :for={agent <- @agents}
              value={agent.id}
              selected={@filters["agent_id"] == agent.id}
            >
              {agent.external_id}
            </option>
          </select>

          <select
            class="g-select g-select-sm"
            phx-change="filter"
            name="action"
            value={@filters["action"]}
          >
            <option value="all">All actions</option>
            <option value="query" selected={@filters["action"] == "query"}>Query</option>
            <option value="execute" selected={@filters["action"] == "execute"}>Execute</option>
            <option value="propose" selected={@filters["action"] == "propose"}>Propose</option>
          </select>

          <select
            class="g-select g-select-sm"
            phx-change="filter"
            name="outcome"
            value={@filters["outcome"]}
          >
            <option value="all">All outcomes</option>
            <option value="success" selected={@filters["outcome"] == "success"}>Success</option>
            <option value="followed" selected={@filters["outcome"] == "followed"}>Followed</option>
            <option value="flagged" selected={@filters["outcome"] == "flagged"}>Flagged</option>
            <option value="denied" selected={@filters["outcome"] == "denied"}>Denied</option>
            <option value="ignored" selected={@filters["outcome"] == "ignored"}>Ignored</option>
          </select>

          <input
            type="date"
            class="g-input g-input-sm"
            name="from"
            value={@filters["from"]}
            phx-change="filter"
            phx-debounce="500"
            placeholder="From"
          />
          <input
            type="date"
            class="g-input g-input-sm"
            name="to"
            value={@filters["to"]}
            phx-change="filter"
            phx-debounce="500"
            placeholder="To"
          />

          <button
            type="button"
            class="g-btn g-btn-ghost"
            phx-click="clear_filters"
            style="font-size:11px;padding:4px 10px"
          >
            Clear
          </button>
        </div>
      </div>

      <div class="g-audit-log-table">
        <div class="g-audit-log-head">
          <div>Outcome</div>
          <div>Agent</div>
          <div>Action</div>
          <div>Target</div>
          <div>Governed by</div>
          <div>Latency</div>
          <div>When</div>
        </div>
        <div id="audit-entries" phx-update="stream">
          <div
            :for={{dom_id, entry} <- @streams.audit_entries}
            id={dom_id}
            class="g-audit-log-row"
          >
            <div>
              <span class={"g-badge g-badge-#{entry.outcome}"}>
                {outcome_label(entry.outcome)}
              </span>
            </div>
            <div class="g-mono" style="font-size:11px">
              {entry.agent_id && String.slice(to_string(entry.agent_id), 0, 12)}
            </div>
            <div style="font-size:11px;color:var(--g-text-tertiary)">
              {action_label(entry.action)}
            </div>
            <div class="g-mono" style="font-size:11px">{String.slice(entry.target_id, 0, 16)}</div>
            <div style="font-size:10px;color:var(--g-text-tertiary)">
              {Enum.join(entry.governed_by, ", ")}
            </div>
            <div style="font-size:11px">{entry.latency_ms && "#{entry.latency_ms}ms"}</div>
            <div style="font-size:11px;color:var(--g-text-tertiary)">
              {Calendar.strftime(entry.inserted_at, "%b %d %H:%M")}
            </div>
          </div>
        </div>

        <div :if={@no_entries} class="g-empty-state" style="padding:40px;text-align:center">
          No audit entries match the current filters.
        </div>
      </div>
    </div>
    """
  end
end
