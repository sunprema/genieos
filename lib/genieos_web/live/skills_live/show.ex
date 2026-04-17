defmodule GenieosWeb.SkillsLive.Show do
  use GenieosWeb, :live_view

  alias Genieos.Skills
  alias Genieos.Graph
  alias Genieos.Decisions
  alias Genieos.Audit

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "skills:changed")
    end

    {:ok,
     socket
     |> assign(:current_scope, %{page: :skills})
     |> assign(:modal_open, false)
     |> assign(:reject_form_open, false)
     |> assign(:rejection_reason, "")}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    case Skills.get_skill(id, authorize?: false, load: [:success_rate]) do
      {:ok, skill} ->
        {:noreply, load_skill_data(socket, skill)}

      {:error, _} ->
        {:noreply,
         socket
         |> put_flash(:error, "Skill not found.")
         |> push_navigate(to: ~p"/skills")}
    end
  end

  @impl true
  def handle_event("open_modal", _params, socket) do
    {:noreply, assign(socket, :modal_open, true)}
  end

  def handle_event("certify", _params, socket) do
    case Skills.certify_skill(socket.assigns.skill, authorize?: false) do
      {:ok, skill} ->
        {:noreply,
         socket
         |> put_flash(:info, "Skill certified.")
         |> assign(:skill, skill)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not certify: #{inspect(reason)}")}
    end
  end

  def handle_event("show_reject_form", _params, socket) do
    {:noreply, assign(socket, reject_form_open: true, rejection_reason: "")}
  end

  def handle_event("hide_reject_form", _params, socket) do
    {:noreply, assign(socket, :reject_form_open, false)}
  end

  def handle_event("update_rejection_reason", %{"reason" => reason}, socket) do
    {:noreply, assign(socket, :rejection_reason, reason)}
  end

  def handle_event("reject", _params, socket) do
    reason = String.trim(socket.assigns.rejection_reason)

    if reason == "" do
      {:noreply, put_flash(socket, :error, "Rejection reason is required.")}
    else
      case Skills.reject_skill(socket.assigns.skill, reason, authorize?: false) do
        {:ok, skill} ->
          {:noreply,
           socket
           |> put_flash(:info, "Skill rejected.")
           |> assign(:skill, skill)
           |> assign(:reject_form_open, false)}

        {:error, reason_err} ->
          {:noreply, put_flash(socket, :error, "Could not reject: #{inspect(reason_err)}")}
      end
    end
  end

  @impl true
  def handle_info(:close_edge_modal, socket) do
    {:noreply, assign(socket, :modal_open, false)}
  end

  def handle_info(:reload_edges, socket) do
    {:noreply, reload_edges(socket)}
  end

  def handle_info({:edge_created, _edge}, socket) do
    {:noreply,
     socket
     |> put_flash(:info, "Governance rule added.")
     |> assign(:modal_open, false)
     |> reload_edges()}
  end

  def handle_info({:edge_error, msg}, socket) do
    {:noreply, put_flash(socket, :error, msg)}
  end

  def handle_info(_msg, socket) do
    case Skills.get_skill(socket.assigns.skill.id, authorize?: false, load: [:success_rate]) do
      {:ok, skill} -> {:noreply, load_skill_data(socket, skill)}
      {:error, _} -> {:noreply, socket}
    end
  end

  # --- private helpers ---

  defp load_skill_data(socket, skill) do
    edges = fetch_edges(skill.id)
    adr_map = build_adr_map(edges)

    accepted_adrs =
      Decisions.list_adrs!(authorize?: false) |> Enum.filter(&(&1.status == :accepted))

    audit_entries = Audit.list_for_skill!(skill.id)

    socket
    |> assign(:skill, skill)
    |> assign(:edges, edges)
    |> assign(:adr_map, adr_map)
    |> assign(:accepted_adrs, accepted_adrs)
    |> assign(:audit_entries, audit_entries)
  end

  defp reload_edges(socket) do
    edges = fetch_edges(socket.assigns.skill.id)
    adr_map = build_adr_map(edges)
    assign(socket, edges: edges, adr_map: adr_map)
  end

  defp fetch_edges(skill_id) do
    case Graph.get_all_edges_for_skill(skill_id) do
      {:ok, edges} -> edges
      _ -> []
    end
  end

  defp build_adr_map(edges) do
    source_ids = edges |> Enum.map(& &1.source_id) |> Enum.uniq()

    Map.new(source_ids, fn id ->
      case Decisions.get_adr(id, authorize?: false) do
        {:ok, adr} -> {id, adr}
        _ -> {id, nil}
      end
    end)
  end

  defp status_label(:pending), do: "Pending"
  defp status_label(:review), do: "In Review"
  defp status_label(:certified), do: "Certified"
  defp status_label(:rejected), do: "Rejected"
  defp status_label(s), do: to_string(s)

  defp risk_label(:safe), do: "Safe"
  defp risk_label(:destructive), do: "Destructive"
  defp risk_label(r), do: to_string(r)

  defp exec_type_label(:elixir), do: "Elixir"
  defp exec_type_label(:shell), do: "Shell"
  defp exec_type_label(:http), do: "HTTP"
  defp exec_type_label(t), do: to_string(t)

  defp outcome_label(:success), do: "Success"
  defp outcome_label(:followed), do: "Followed"
  defp outcome_label(:flagged), do: "Flagged"
  defp outcome_label(:denied), do: "Denied"
  defp outcome_label(:ignored), do: "Ignored"
  defp outcome_label(o), do: to_string(o)

  defp success_rate_pct(skill) do
    Float.round(skill.success_rate || 0.0, 1)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-topbar">
      <span class="g-topbar-title">Skills</span>
    </div>
    <div class="g-body">
      <div class="g-breadcrumb">
        <.link navigate={~p"/skills"} class="g-crumb">Skills</.link>
        <span class="g-sep">›</span>
        <span class="g-crumb g-crumb-current">{@skill.name}</span>
      </div>

      <div class="g-detail-header">
        <div>
          <div class="g-detail-title">{@skill.name}</div>
          <div class="g-detail-meta">
            <span class="g-detail-module">v{@skill.version}</span>
            <span :if={@skill.skill_type == :context}>Context</span>
            <span :if={@skill.skill_type != :context}>{exec_type_label(@skill.execution_type)}</span>
          </div>
          <div style="margin-top:8px">{@skill.description}</div>
        </div>
        <div class="g-detail-actions">
          <span class={"g-badge g-badge-#{@skill.status}"}>{status_label(@skill.status)}</span>
          <span class={"g-badge g-badge-risk-#{@skill.risk}"}>{risk_label(@skill.risk)}</span>
          <button
            :if={@skill.status in [:pending, :review]}
            phx-click="certify"
            class="g-btn g-btn-success"
            data-confirm="Certify this skill?"
          >
            Certify
          </button>
          <button
            :if={@skill.status not in [:rejected, :deprecated]}
            phx-click="show_reject_form"
            class="g-btn g-btn-danger"
          >
            Reject
          </button>
        </div>
      </div>

      <div :if={@reject_form_open} class="g-info-box" style="margin-bottom:16px">
        <div class="g-field">
          <label class="g-field-label">Rejection reason <span class="g-field-req">*</span></label>
          <input
            type="text"
            class="g-input"
            value={@rejection_reason}
            phx-keyup="update_rejection_reason"
            phx-value-reason=""
            phx-debounce="200"
            placeholder="Explain why this skill is being rejected…"
            name="reason"
          />
        </div>
        <div style="display:flex;gap:8px;margin-top:10px">
          <button phx-click="reject" class="g-btn g-btn-danger">Confirm reject</button>
          <button phx-click="hide_reject_form" class="g-btn g-btn-ghost">Cancel</button>
        </div>
      </div>

      <div class="g-detail-body">
        <%!-- Context skill: full-width guidance --%>
        <div :if={@skill.skill_type == :context and @skill.guidance} class="g-detail-section">
          <div class="g-detail-section-label">Guidance document</div>
          <div class="g-prose">{Phoenix.HTML.raw(MDEx.to_html!(@skill.guidance))}</div>
        </div>

        <%!-- Execution skills: stats + guidance + schema --%>
        <div :if={@skill.skill_type != :context} class="g-detail-section">
          <div class="g-detail-section-label">Execution stats</div>
          <div class="g-skill-stats-row">
            <div class="g-skill-stat-card">
              <div class="g-skill-stat-value">{@skill.executions}</div>
              <div class="g-skill-stat-label">Total executions</div>
            </div>
            <div class="g-skill-stat-card">
              <div class="g-skill-stat-value">{success_rate_pct(@skill)}%</div>
              <div class="g-skill-stat-label">Success rate</div>
            </div>
            <div class="g-skill-stat-card">
              <div class="g-skill-stat-value">{@skill.timeout_ms || "—"}ms</div>
              <div class="g-skill-stat-label">Timeout</div>
            </div>
          </div>
        </div>

        <div :if={@skill.skill_type != :context and @skill.guidance} class="g-detail-section">
          <div class="g-detail-section-label">Guidance</div>
          <div class="g-prose">{Phoenix.HTML.raw(MDEx.to_html!(@skill.guidance))}</div>
        </div>

        <div :if={@skill.skill_type != :context} class="g-detail-section">
          <div class="g-detail-section-label">Input schema</div>
          <pre class="g-code-block">{Jason.encode!(@skill.input_schema, pretty: true)}</pre>
        </div>

        <%!-- Governance edges panel --%>
        <div class="g-detail-section">
          <div
            class="g-detail-section-label"
            style="display:flex;align-items:center;justify-content:space-between"
          >
            <span>Governance rules ({length(@edges)})</span>
            <button
              type="button"
              class="g-btn g-btn-secondary"
              phx-click="open_modal"
            >
              + Add rule
            </button>
          </div>

          <div :if={@edges == []} class="g-empty-state" style="padding:20px 0">
            No governance rules. Add a rule to enforce decision constraints on this skill.
          </div>

          <div :if={@edges != []} class="g-edge-list">
            <.live_component
              :for={edge <- @edges}
              module={GenieosWeb.SkillsLive.EdgeRow}
              id={"edge-row-#{edge.id}"}
              edge={edge}
              adr={@adr_map[edge.source_id]}
              skill={@skill}
            />
          </div>
        </div>

        <%!-- Execution history --%>
        <div class="g-detail-section">
          <div class="g-detail-section-label">Execution history (last 20)</div>
          <div :if={@audit_entries == []} class="g-empty-state" style="padding:20px 0">
            No execution history yet.
          </div>
          <div :if={@audit_entries != []} class="g-audit-table">
            <div class="g-audit-table-head">
              <div>Outcome</div>
              <div>Agent</div>
              <div>Governed by</div>
              <div>Latency</div>
              <div>When</div>
            </div>
            <div :for={entry <- @audit_entries} class="g-audit-table-row">
              <div>
                <span class={"g-badge g-badge-#{entry.outcome}"}>{outcome_label(entry.outcome)}</span>
              </div>
              <div class="g-mono">{entry.agent_id && String.slice(entry.agent_id, 0, 12)}</div>
              <div style="font-size:11px;color:var(--g-text-tertiary)">
                {Enum.join(entry.governed_by, ", ")}
              </div>
              <div>{entry.latency_ms && "#{entry.latency_ms}ms"}</div>
              <div style="font-size:11px;color:var(--g-text-tertiary)">
                {Calendar.strftime(entry.inserted_at, "%b %d %H:%M")}
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    <.live_component
      module={GenieosWeb.SkillsLive.EdgeModal}
      id="edge-modal"
      open={@modal_open}
      skill={@skill}
      accepted_adrs={@accepted_adrs}
    />
    """
  end
end
