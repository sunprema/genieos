defmodule GenieosWeb.AgentsLive.Index do
  use GenieosWeb, :live_view

  alias Genieos.Agents

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "agents:changed")
    end

    agents = load_agents()

    socket =
      socket
      |> assign(:current_scope, %{page: :agents})
      |> assign(:agents, agents)
      |> assign(:selected_agent, nil)
      |> assign(:slide_over_open, false)

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("open_slide_over", %{"id" => id}, socket) do
    case Agents.get_agent(id,
           authorize?: false,
           load: [:queries_24h, :compliance_rate, :entries_30d]
         ) do
      {:ok, agent} ->
        {:noreply, assign(socket, selected_agent: agent, slide_over_open: true)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Agent not found.")}
    end
  end

  def handle_event("close_slide_over", _params, socket) do
    {:noreply, assign(socket, slide_over_open: false, selected_agent: nil)}
  end

  @impl true
  def handle_info(:close_slide_over, socket) do
    {:noreply, assign(socket, slide_over_open: false, selected_agent: nil)}
  end

  def handle_info({:agent_blocked, agent_id}, socket) do
    case Agents.get_agent(agent_id,
           authorize?: false,
           load: [:queries_24h, :compliance_rate, :entries_30d]
         ) do
      {:ok, agent} ->
        agents = load_agents()

        {:noreply,
         socket
         |> assign(:agents, agents)
         |> assign(:selected_agent, agent)}

      {:error, _} ->
        {:noreply, socket}
    end
  end

  def handle_info(_msg, socket) do
    {:noreply, assign(socket, :agents, load_agents())}
  end

  # --- private helpers ---

  defp load_agents do
    Agents.list_agents!(
      authorize?: false,
      load: [:queries_24h, :compliance_rate, :entries_30d]
    )
  end

  defp status_color(:active), do: "var(--g-green)"
  defp status_color(:idle), do: "var(--g-text-tertiary)"
  defp status_color(:blocked), do: "var(--g-red)"
  defp status_color(_), do: "var(--g-text-tertiary)"

  defp status_label(:active), do: "Active"
  defp status_label(:idle), do: "Idle"
  defp status_label(:blocked), do: "Blocked"
  defp status_label(s), do: to_string(s)

  defp role_label(:junior_patcher), do: "Junior patcher"
  defp role_label(:senior_architect), do: "Senior architect"
  defp role_label(:code_reviewer), do: "Code reviewer"
  defp role_label(:devops), do: "DevOps"
  defp role_label(r), do: to_string(r)

  defp compliance_pct(agent) do
    Float.round(agent.compliance_rate || 0.0, 1)
  end

  defp relative_time(nil), do: "never"

  defp relative_time(dt) do
    diff = DateTime.diff(DateTime.utc_now(), dt, :second)

    cond do
      diff < 60 -> "just now"
      diff < 3600 -> "#{div(diff, 60)}m ago"
      diff < 86400 -> "#{div(diff, 3600)}h ago"
      true -> "#{div(diff, 86400)}d ago"
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-page-header">
      <div>
        <div class="g-page-title">Agents</div>
        <div class="g-page-sub">Registered AI agents and their compliance status</div>
      </div>
    </div>

    <div :if={@agents == []} class="g-empty-state">
      No agents registered yet. Agents register automatically when they make their first MCP call.
    </div>

    <div :if={@agents != []} class="g-agent-table">
      <div class="g-agent-table-head">
        <div></div>
        <div>Agent ID</div>
        <div>Role</div>
        <div>Queries 24h</div>
        <div>Compliance</div>
        <div>Last active</div>
      </div>
      <div
        :for={agent <- @agents}
        class="g-agent-table-row"
        phx-click="open_slide_over"
        phx-value-id={agent.id}
      >
        <div>
          <div
            class="g-status-dot"
            style={"background:#{status_color(agent.status)}"}
            title={status_label(agent.status)}
          >
          </div>
        </div>
        <div class="g-mono g-agent-id">{agent.external_id}</div>
        <div class="g-agent-role">{role_label(agent.role)}</div>
        <div class="g-agent-queries">{agent.queries_24h}</div>
        <div class="g-agent-compliance">
          <div class="g-compliance-bar-track">
            <div
              class="g-compliance-bar-fill"
              style={"width:#{min(compliance_pct(agent), 100)}%"}
            >
            </div>
          </div>
          <span class="g-compliance-pct">{compliance_pct(agent)}%</span>
        </div>
        <div class="g-agent-last-active">{relative_time(agent.last_seen_at)}</div>
      </div>
    </div>

    <.live_component
      :if={@slide_over_open && @selected_agent != nil}
      module={GenieosWeb.AgentsLive.SlideOver}
      id="agent-slide-over"
      agent={@selected_agent}
    />
    """
  end
end
