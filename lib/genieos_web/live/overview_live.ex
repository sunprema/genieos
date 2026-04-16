defmodule GenieosWeb.OverviewLive do
  use GenieosWeb, :live_view

  require Ash.Query

  @audit_page_size 10

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "adrs:changed")
      Phoenix.PubSub.subscribe(Genieos.PubSub, "skills:changed")
      Phoenix.PubSub.subscribe(Genieos.PubSub, "agents:changed")
      Phoenix.PubSub.subscribe(Genieos.PubSub, "audit:new")
      Phoenix.PubSub.subscribe(Genieos.PubSub, "approvals:new")
    end

    {:ok,
     socket
     |> assign_page_data()
     |> assign(:active_filter, "all")
     |> assign(:current_scope, %{page: :overview})}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    {:noreply, socket}
  end

  # ── PubSub handlers ────────────────────────────────────────────────────

  @impl true
  def handle_info({:adr_accepted, _adr}, socket) do
    {:noreply, reload_adrs(socket)}
  end

  def handle_info({:adr_proposed, _adr}, socket) do
    {:noreply, reload_adrs(socket)}
  end

  def handle_info(:adrs_changed, socket) do
    {:noreply, reload_adrs(socket)}
  end

  def handle_info(:agents_changed, socket) do
    {:noreply, reload_agents(socket)}
  end

  def handle_info(:skills_changed, socket) do
    {:noreply, reload_skills(socket)}
  end

  def handle_info(:audit_new, socket) do
    entries = Genieos.Audit.list_recent(@audit_page_size)
    {:noreply, assign(socket, audit_entries: entries)}
  end

  def handle_info({:approval_request, _request}, socket) do
    pending = load_pending_approvals()
    {:noreply, assign(socket, pending_approvals: pending)}
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  # ── Event handlers ──────────────────────────────────────────────────────

  @impl true
  def handle_event("filter", %{"status" => status}, socket) do
    filtered = filter_adrs(socket.assigns.all_adrs, status)
    {:noreply, assign(socket, filtered_adrs: filtered, active_filter: status)}
  end

  def handle_event("dismiss_conflict", _params, socket) do
    {:noreply, assign(socket, conflict_dismissed: true)}
  end

  def handle_event("load_more_audit", _params, socket) do
    offset = socket.assigns.audit_offset + @audit_page_size
    more = Genieos.Audit.list_recent(@audit_page_size, offset)
    updated = socket.assigns.audit_entries ++ more

    {:noreply,
     assign(socket,
       audit_entries: updated,
       audit_offset: offset,
       audit_has_more: length(more) == @audit_page_size
     )}
  end

  # ── Render ────────────────────────────────────────────────────────────

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-topbar">
      <span class="g-topbar-title">Overview</span>
      <div style="display:flex;gap:8px;">
        <a href="/decisions/new" class="g-btn">+ New ADR</a>
        <a href="/skills/new" class="g-btn g-btn-primary">+ New skill</a>
      </div>
    </div>

    <.g_conflict_bar :if={not @conflict_dismissed} conflicts={@pending_conflicts} />
    <.g_approval_bar requests={@pending_approvals} />

    <div class="g-body">
      <%!-- Stat cards --%>
      <div style="display:grid; grid-template-columns:repeat(4,minmax(0,1fr)); gap:10px;">
        <div class="g-stat-card">
          <div class="g-stat-label">Active agents</div>
          <div class="g-stat-value">{@stats.active_agents}</div>
          <div class="g-stat-sub">{@stats.blocked_agents} blocked · RBAC enforced</div>
        </div>
        <div class="g-stat-card">
          <div class="g-stat-label">Accepted ADRs</div>
          <div class="g-stat-value">{@stats.accepted_adrs}</div>
          <div class="g-stat-sub">{@stats.locked_adrs} locked · {@stats.proposed_adrs} proposed</div>
        </div>
        <div class="g-stat-card">
          <div class="g-stat-label">Certified skills</div>
          <div class="g-stat-value">{@stats.certified_skills}</div>
          <div class="g-stat-sub">
            {@stats.pending_skills} pending · {@stats.review_skills} in review
          </div>
        </div>
        <div class="g-stat-card">
          <div class="g-stat-label">Compliance rate</div>
          <div class="g-stat-value">{format_compliance(@stats.compliance_rate)}%</div>
          <div class="g-stat-sub">across {@stats.active_agents} active agents</div>
        </div>
      </div>

      <%!-- Two-column: Decision registry + Agent roster --%>
      <div style="display:grid; grid-template-columns:minmax(0,1.4fr) minmax(0,1fr); gap:12px;">
        <%!-- Decision registry panel --%>
        <div class="g-panel">
          <div class="g-panel-header">
            <span class="g-panel-title">Decision registry</span>
            <span class="g-panel-count">{length(@all_adrs)} records</span>
          </div>
          <.g_filter_pills
            options={[
              {"All", "all"},
              {"Accepted", "accepted"},
              {"Proposed", "proposed"},
              {"Deprecated", "deprecated"}
            ]}
            selected={@active_filter}
          />
          <div>
            <div :for={adr <- @filtered_adrs} class="g-adr-row">
              <span class="g-adr-id">{adr_short_id(adr)}</span>
              <span class="g-adr-title">{adr.title}</span>
              <span :if={adr.locked} style="font-size:10px;opacity:.45;">🔒</span>
              <span class="g-adr-age">{time_ago(adr.inserted_at)}</span>
              <.g_badge status={adr.status} />
            </div>
            <div :if={@filtered_adrs == []} class="g-adr-row" style="color:var(--g-text-tertiary);">
              No decisions match this filter.
            </div>
          </div>
        </div>

        <%!-- Agent roster panel --%>
        <div class="g-panel">
          <div class="g-panel-header">
            <span class="g-panel-title">Agent roster</span>
            <span class="g-panel-count">{length(@agents)} agents</span>
          </div>
          <div>
            <div :for={agent <- @agents} class="g-agent-row">
              <.g_status_dot status={agent.status} />
              <span class="g-agent-id">{String.slice(agent.external_id, 0, 16)}</span>
              <span class="g-agent-role">{humanize_role(agent.role)}</span>
              <div class="g-compliance-wrap">
                <.g_progress_bar
                  value={trunc(agent.compliance_rate || 0)}
                  warn={agent.compliance_rate < 90}
                />
                <span class="g-compliance-label">{format_compliance(agent.compliance_rate)}%</span>
              </div>
              <span class="g-agent-last">{agent_last_seen(agent)}</span>
            </div>
            <div :if={@agents == []} class="g-agent-row" style="color:var(--g-text-tertiary);">
              No agents connected.
            </div>
          </div>
        </div>
      </div>

      <%!-- Skill library --%>
      <div class="g-panel">
        <div class="g-panel-header">
          <span class="g-panel-title">Skill library</span>
          <span class="g-panel-count">{length(@skills)} skills</span>
        </div>
        <div style="display:grid; grid-template-columns:repeat(3,minmax(0,1fr));">
          <div
            :for={{skill, idx} <- Enum.with_index(@skills)}
            class="g-skill-row"
            style={skill_grid_style(idx, length(@skills))}
          >
            <div class="g-skill-top">
              <span class="g-skill-name">{skill.name}</span>
              <.g_badge status={skill.risk} />
              <.g_badge status={skill.status} />
            </div>
            <div class="g-skill-meta">
              <.g_progress_bar
                :if={skill.executions > 0}
                value={trunc(skill.success_rate || 0)}
                warn={skill.executions > 0 && (skill.success_rate || 0) < 99}
              />
              <span class="g-skill-stat">
                {if skill.executions > 0,
                  do:
                    "#{format_number(skill.executions)} exec · #{format_compliance(skill.success_rate)}%",
                  else: "Not yet deployed"}
              </span>
            </div>
          </div>
          <div :if={@skills == []} class="g-skill-row" style="color:var(--g-text-tertiary);">
            No skills found.
          </div>
        </div>
      </div>

      <%!-- Audit log --%>
      <div class="g-panel">
        <div class="g-panel-header">
          <span class="g-panel-title">Audit log</span>
        </div>
        <table class="g-audit-table">
          <thead>
            <tr>
              <th>Time</th>
              <th>Agent</th>
              <th>Action</th>
              <th>Target</th>
              <th>Outcome</th>
              <th>Latency</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={entry <- @audit_entries}>
              <td class="g-audit-mono">{format_time(entry.inserted_at)}</td>
              <td class="g-audit-agent">
                {(entry.agent_id && String.slice(entry.agent_id, 0, 12)) || "—"}
              </td>
              <td>{humanize_action(entry.action)}</td>
              <td class="g-audit-mono">
                {(entry.target_id && String.slice(entry.target_id, 0, 12)) || "—"}
              </td>
              <td class={["g-outcome-#{entry.outcome}"]}>{humanize_outcome(entry.outcome)}</td>
              <td class="g-audit-mono">
                {if entry.latency_ms, do: "#{entry.latency_ms}ms", else: "—"}
              </td>
            </tr>
            <tr :if={@audit_entries == []}>
              <td colspan="6" style="text-align:center; color:var(--g-text-tertiary);">
                No audit entries yet.
              </td>
            </tr>
          </tbody>
        </table>
        <button :if={@audit_has_more} class="g-load-more" phx-click="load_more_audit">
          Load more
        </button>
      </div>
    </div>
    """
  end

  # ── Private helpers ───────────────────────────────────────────────────

  defp assign_page_data(socket) do
    all_adrs = load_adrs()
    agents = load_agents()
    skills = load_skills()
    audit_entries = Genieos.Audit.list_recent(@audit_page_size)
    pending_approvals = load_pending_approvals()
    pending_conflicts = load_pending_conflicts(all_adrs)

    stats = compute_stats(all_adrs, agents, skills)

    socket
    |> assign(:all_adrs, all_adrs)
    |> assign(:filtered_adrs, all_adrs)
    |> assign(:agents, agents)
    |> assign(:skills, skills)
    |> assign(:audit_entries, audit_entries)
    |> assign(:audit_offset, 0)
    |> assign(:audit_has_more, length(audit_entries) == @audit_page_size)
    |> assign(:pending_approvals, pending_approvals)
    |> assign(:pending_conflicts, pending_conflicts)
    |> assign(:conflict_dismissed, false)
    |> assign(:stats, stats)
    |> assign(:active_agent_count, stats.active_agents)
  end

  defp load_adrs do
    require Ash.Query

    Genieos.Decisions.ADR
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read!(authorize?: false)
  end

  defp load_agents do
    require Ash.Query

    Genieos.Agents.Agent
    |> Ash.Query.load([:compliance_rate, :queries_24h])
    |> Ash.Query.sort(last_seen_at: :desc)
    |> Ash.read!(authorize?: false)
  end

  defp load_skills do
    require Ash.Query

    Genieos.Skills.Skill
    |> Ash.Query.load([:success_rate])
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read!(authorize?: false)
  end

  defp load_pending_approvals do
    require Ash.Query

    Genieos.MCP.ApprovalRequest
    |> Ash.Query.filter(status == :pending)
    |> Ash.read!(authorize?: false)
  end

  defp load_pending_conflicts(all_adrs) do
    proposed = Enum.filter(all_adrs, &(&1.status == :proposed))
    locked_titles = all_adrs |> Enum.filter(& &1.locked) |> Enum.map(& &1.title)

    Enum.filter(proposed, fn adr ->
      Enum.any?(locked_titles, fn locked ->
        String.jaro_distance(String.downcase(adr.title), String.downcase(locked)) > 0.82
      end)
    end)
  end

  defp compute_stats(adrs, agents, skills) do
    %{
      active_agents: Enum.count(agents, &(&1.status == :active)),
      blocked_agents: Enum.count(agents, &(&1.status == :blocked)),
      accepted_adrs: Enum.count(adrs, &(&1.status == :accepted)),
      locked_adrs: Enum.count(adrs, & &1.locked),
      proposed_adrs: Enum.count(adrs, &(&1.status == :proposed)),
      certified_skills: Enum.count(skills, &(&1.status == :certified)),
      pending_skills: Enum.count(skills, &(&1.status == :pending)),
      review_skills: Enum.count(skills, &(&1.status == :review)),
      compliance_rate: compute_compliance_rate(agents)
    }
  end

  defp compute_compliance_rate([]), do: 0.0

  defp compute_compliance_rate(agents) do
    rates = Enum.map(agents, &(&1.compliance_rate || 0.0))
    Enum.sum(rates) / length(rates)
  end

  defp reload_adrs(socket) do
    all_adrs = load_adrs()
    filtered = filter_adrs(all_adrs, socket.assigns.active_filter)
    conflicts = load_pending_conflicts(all_adrs)
    stats = compute_stats(all_adrs, socket.assigns.agents, socket.assigns.skills)

    socket
    |> assign(:all_adrs, all_adrs)
    |> assign(:filtered_adrs, filtered)
    |> assign(:pending_conflicts, conflicts)
    |> assign(:stats, stats)
    |> assign(:active_agent_count, stats.active_agents)
  end

  defp reload_agents(socket) do
    agents = load_agents()
    stats = compute_stats(socket.assigns.all_adrs, agents, socket.assigns.skills)

    socket
    |> assign(:agents, agents)
    |> assign(:stats, stats)
    |> assign(:active_agent_count, stats.active_agents)
  end

  defp reload_skills(socket) do
    skills = load_skills()
    stats = compute_stats(socket.assigns.all_adrs, socket.assigns.agents, skills)

    socket
    |> assign(:skills, skills)
    |> assign(:stats, stats)
  end

  defp filter_adrs(adrs, "all"), do: adrs
  defp filter_adrs(adrs, status), do: Enum.filter(adrs, &(to_string(&1.status) == status))

  # ── Formatting helpers ────────────────────────────────────────────────

  defp adr_short_id(adr) do
    # Use a stable short ID derived from insertion order
    "ADR-#{String.slice(adr.id, 0, 4) |> String.upcase()}"
  end

  defp time_ago(nil), do: "—"

  defp time_ago(dt) do
    diff = DateTime.diff(DateTime.utc_now(), dt, :second)

    cond do
      diff < 60 -> "#{diff}s ago"
      diff < 3600 -> "#{div(diff, 60)}m ago"
      diff < 86_400 -> "#{div(diff, 3600)}h ago"
      true -> "#{div(diff, 86_400)}d ago"
    end
  end

  defp agent_last_seen(%{last_seen_at: nil}), do: "never"
  defp agent_last_seen(%{last_seen_at: dt}), do: time_ago(dt)

  defp humanize_role(:senior_architect), do: "senior-architect"
  defp humanize_role(:junior_patcher), do: "junior-patcher"
  defp humanize_role(:code_reviewer), do: "code-reviewer"
  defp humanize_role(:devops), do: "devops"
  defp humanize_role(r), do: to_string(r)

  defp humanize_action(:query), do: "Query"
  defp humanize_action(:execute), do: "Execute"
  defp humanize_action(:propose), do: "Propose"
  defp humanize_action(a), do: to_string(a) |> String.capitalize()

  defp humanize_outcome(:followed), do: "Followed"
  defp humanize_outcome(:success), do: "Success"
  defp humanize_outcome(:flagged), do: "Flagged"
  defp humanize_outcome(:denied), do: "Denied"
  defp humanize_outcome(:ignored), do: "Ignored"
  defp humanize_outcome(o), do: to_string(o) |> String.capitalize()

  defp format_compliance(nil), do: "0.0"
  defp format_compliance(rate), do: :erlang.float_to_binary(rate / 1.0, decimals: 1)

  defp format_time(nil), do: "—"

  defp format_time(dt) do
    "#{String.pad_leading("#{dt.hour}", 2, "0")}:#{String.pad_leading("#{dt.minute}", 2, "0")}:#{String.pad_leading("#{dt.second}", 2, "0")}"
  end

  defp format_number(n) when n >= 1000, do: "#{div(n, 1000)}k"
  defp format_number(n), do: to_string(n)

  defp skill_grid_style(idx, total) do
    col = rem(idx, 3)
    row = div(idx, 3)
    _total_rows = div(total - 1, 3)

    styles = []

    styles =
      if col < 2,
        do: ["border-right: 0.5px solid var(--g-border-tertiary)" | styles],
        else: styles

    styles =
      if row > 0, do: ["border-top: 0.5px solid var(--g-border-tertiary)" | styles], else: styles

    Enum.join(styles, "; ")
  end
end
