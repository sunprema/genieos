defmodule GenieosWeb.AgentsLive.SlideOver do
  use GenieosWeb, :live_component

  alias Genieos.Agents
  alias Genieos.Audit

  @impl true
  def update(assigns, socket) do
    audit_entries = Audit.list_for_agent!(assigns.agent.id, authorize?: false)

    socket =
      socket
      |> assign(assigns)
      |> assign(:audit_entries, audit_entries)
      |> assign(:block_form_open, false)
      |> assign(:block_reason, "")
      |> assign(:error, nil)

    {:ok, socket}
  end

  @impl true
  def handle_event("close", _params, socket) do
    send(self(), :close_slide_over)
    {:noreply, socket}
  end

  def handle_event("show_block_form", _params, socket) do
    {:noreply, assign(socket, block_form_open: true, error: nil)}
  end

  def handle_event("hide_block_form", _params, socket) do
    {:noreply, assign(socket, block_form_open: false, block_reason: "", error: nil)}
  end

  def handle_event("update_block_reason", %{"reason" => reason}, socket) do
    {:noreply, assign(socket, :block_reason, reason)}
  end

  def handle_event("block_agent", _params, socket) do
    reason = String.trim(socket.assigns.block_reason)

    if reason == "" do
      {:noreply, assign_error(socket, "Block reason is required.")}
    else
      case Agents.block_agent(socket.assigns.agent, reason, authorize?: false) do
        {:ok, updated} ->
          send(self(), {:agent_blocked, updated.id})

          {:noreply,
           socket
           |> assign(:agent, updated)
           |> assign(:block_form_open, false)
           |> assign(:block_reason, "")}

        {:error, reason_err} ->
          {:noreply, assign_error(socket, "Could not block: #{inspect(reason_err)}")}
      end
    end
  end

  def handle_event("unblock_agent", _params, socket) do
    case Agents.unblock_agent(socket.assigns.agent, authorize?: false) do
      {:ok, updated} ->
        send(self(), {:agent_blocked, updated.id})
        {:noreply, assign(socket, :agent, updated)}

      {:error, reason_err} ->
        {:noreply, assign_error(socket, "Could not unblock: #{inspect(reason_err)}")}
    end
  end

  # --- private helpers ---

  defp assign_error(socket, msg) do
    assign(socket, :error, msg)
  end

  defp status_label(:active), do: "Active"
  defp status_label(:idle), do: "Idle"
  defp status_label(:blocked), do: "Blocked"
  defp status_label(s), do: to_string(s)

  defp role_label(:junior_patcher), do: "Junior patcher"
  defp role_label(:senior_architect), do: "Senior architect"
  defp role_label(:code_reviewer), do: "Code reviewer"
  defp role_label(:devops), do: "DevOps"
  defp role_label(r), do: to_string(r)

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

  defp compliance_pct(agent) do
    Float.round(agent.compliance_rate || 0.0, 1)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <div class="g-slide-over-backdrop" phx-click="close" phx-target={@myself}></div>
      <div class="g-slide-over">
        <div class="g-slide-over-header">
          <div>
            <div class="g-slide-over-title">{@agent.external_id}</div>
            <div class="g-slide-over-sub">{role_label(@agent.role)}</div>
          </div>
          <button
            type="button"
            class="g-modal-close"
            phx-click="close"
            phx-target={@myself}
          >
            ×
          </button>
        </div>

        <div class="g-slide-over-body">
          <%!-- Status & compliance --%>
          <div class="g-detail-section">
            <div class="g-detail-section-label">Status</div>
            <div style="display:flex;align-items:center;gap:12px;flex-wrap:wrap">
              <span class={"g-badge g-badge-agent-#{@agent.status}"}>
                {status_label(@agent.status)}
              </span>
              <div
                :if={@agent.status == :blocked && @agent.block_reason}
                style="font-size:12px;color:var(--g-red)"
              >
                Reason: {@agent.block_reason}
              </div>
            </div>
          </div>

          <div class="g-detail-section">
            <div class="g-detail-section-label">Compliance (30 days)</div>
            <div style="display:flex;align-items:center;gap:10px;margin-top:6px">
              <div class="g-compliance-bar-track" style="flex:1;height:6px">
                <div
                  class="g-compliance-bar-fill"
                  style={"width:#{min(compliance_pct(@agent), 100)}%;height:100%"}
                >
                </div>
              </div>
              <span style="font-size:14px;font-weight:500;color:var(--g-text-primary)">
                {compliance_pct(@agent)}%
              </span>
            </div>
          </div>

          <%!-- Block / Unblock actions --%>
          <div class="g-detail-section">
            <div class="g-detail-section-label">Actions</div>
            <div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:6px">
              <button
                :if={@agent.status != :blocked}
                type="button"
                class="g-btn g-btn-danger"
                phx-click="show_block_form"
                phx-target={@myself}
              >
                Block agent
              </button>
              <button
                :if={@agent.status == :blocked}
                type="button"
                class="g-btn g-btn-success"
                phx-click="unblock_agent"
                phx-target={@myself}
              >
                Unblock agent
              </button>
            </div>

            <div :if={@block_form_open} class="g-info-box" style="margin-top:12px">
              <div class="g-field">
                <label class="g-field-label">
                  Block reason <span class="g-field-req">*</span>
                </label>
                <input
                  type="text"
                  class="g-input"
                  value={@block_reason}
                  phx-keyup="update_block_reason"
                  phx-value-reason=""
                  phx-debounce="200"
                  phx-target={@myself}
                  name="reason"
                  placeholder="Explain why this agent is being blocked…"
                />
                <div
                  :if={@error}
                  class="g-field-error"
                  style="margin-top:4px;color:var(--g-red);font-size:12px"
                >
                  {@error}
                </div>
              </div>
              <div style="display:flex;gap:8px;margin-top:10px">
                <button
                  type="button"
                  class="g-btn g-btn-danger"
                  phx-click="block_agent"
                  phx-target={@myself}
                >
                  Confirm block
                </button>
                <button
                  type="button"
                  class="g-btn g-btn-ghost"
                  phx-click="hide_block_form"
                  phx-target={@myself}
                >
                  Cancel
                </button>
              </div>
            </div>
          </div>

          <%!-- Audit history --%>
          <div class="g-detail-section">
            <div class="g-detail-section-label">Recent activity (last 30)</div>
            <div :if={@audit_entries == []} class="g-empty-state" style="padding:16px 0">
              No activity recorded yet.
            </div>
            <div :if={@audit_entries != []} class="g-audit-table" style="margin-top:8px">
              <div class="g-audit-table-head" style="grid-template-columns:80px 80px 1fr 70px">
                <div>Outcome</div>
                <div>Action</div>
                <div>Target</div>
                <div>When</div>
              </div>
              <div
                :for={entry <- @audit_entries}
                class="g-audit-table-row"
                style="grid-template-columns:80px 80px 1fr 70px"
              >
                <div>
                  <span class={"g-badge g-badge-#{entry.outcome}"}>
                    {outcome_label(entry.outcome)}
                  </span>
                </div>
                <div style="font-size:11px;color:var(--g-text-tertiary)">
                  {action_label(entry.action)}
                </div>
                <div
                  class="g-mono"
                  style="font-size:11px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap"
                >
                  {String.slice(entry.target_id, 0, 16)}
                </div>
                <div style="font-size:11px;color:var(--g-text-tertiary)">
                  {Calendar.strftime(entry.inserted_at, "%b %d %H:%M")}
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
