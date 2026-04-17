defmodule GenieosWeb.SkillsLive.Index do
  use GenieosWeb, :live_view

  alias Genieos.Skills

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "skills:changed")
    end

    skills = load_skills()

    socket =
      socket
      |> assign(:current_scope, %{page: :skills})
      |> assign(:all_skills, skills)
      |> assign(:filtered_skills, skills)
      |> assign(:active_filter, "all")

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("filter", %{"status" => status}, socket) do
    filtered = filter_by_status(socket.assigns.all_skills, status)
    {:noreply, assign(socket, filtered_skills: filtered, active_filter: status)}
  end

  @impl true
  def handle_info(_msg, socket) do
    skills = load_skills()
    filtered = filter_by_status(skills, socket.assigns.active_filter)
    {:noreply, assign(socket, all_skills: skills, filtered_skills: filtered)}
  end

  defp load_skills do
    Skills.list_skills!(authorize?: false, load: [:success_rate])
  end

  defp filter_by_status(skills, "all"), do: skills

  defp filter_by_status(skills, status) do
    Enum.filter(skills, &(to_string(&1.status) == status))
  end

  defp status_label(:pending), do: "Pending"
  defp status_label(:review), do: "Review"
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

  defp success_rate_pct(skill) do
    rate = skill.success_rate || 0.0
    Float.round(rate, 1)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-topbar">
      <span class="g-topbar-title">Skill Library</span>

      <div style="display:flex;gap:8px;">
        <.link navigate={~p"/skills/new"} class="g-btn g-btn-primary">
          + New Skill
        </.link>
      </div>
    </div>
    <div class="g-body">
      <div class="g-page-header">
        <div>
          <div class="g-page-sub">Certified workflow procedures available to agents</div>
        </div>
      </div>

      <div class="g-toolbar">
        <div class="g-filter-pills">
          <button
            class={["g-filter-pill", if(@active_filter == "all", do: "active")]}
            phx-click="filter"
            phx-value-status="all"
          >
            All <span class="g-filter-count">{length(@all_skills)}</span>
          </button>
          <button
            class={["g-filter-pill", if(@active_filter == "certified", do: "active")]}
            phx-click="filter"
            phx-value-status="certified"
          >
            Certified
            <span class="g-filter-count">
              {Enum.count(@all_skills, &(&1.status == :certified))}
            </span>
          </button>
          <button
            class={["g-filter-pill", if(@active_filter == "review", do: "active")]}
            phx-click="filter"
            phx-value-status="review"
          >
            Review
            <span class="g-filter-count">
              {Enum.count(@all_skills, &(&1.status == :review))}
            </span>
          </button>
          <button
            class={["g-filter-pill", if(@active_filter == "pending", do: "active")]}
            phx-click="filter"
            phx-value-status="pending"
          >
            Pending
            <span class="g-filter-count">
              {Enum.count(@all_skills, &(&1.status == :pending))}
            </span>
          </button>
          <button
            class={["g-filter-pill", if(@active_filter == "rejected", do: "active")]}
            phx-click="filter"
            phx-value-status="rejected"
          >
            Rejected
            <span class="g-filter-count">
              {Enum.count(@all_skills, &(&1.status == :rejected))}
            </span>
          </button>
        </div>
      </div>

      <div :if={@filtered_skills == []} class="g-empty-state">
        No skills match the current filter.
      </div>

      <div class="g-skill-grid">
        <.link
          :for={skill <- @filtered_skills}
          navigate={~p"/skills/#{skill.id}"}
          class="g-skill-card"
        >
          <div class="g-skill-card-header">
            <div class="g-skill-card-name">{skill.name}</div>
            <div class="g-skill-card-badges">
              <span class={"g-badge g-badge-#{skill.status}"}>{status_label(skill.status)}</span>
              <span class={"g-badge g-badge-risk-#{skill.risk}"}>{risk_label(skill.risk)}</span>
            </div>
          </div>
          <div class="g-skill-card-body">
            <div class="g-skill-card-desc">{skill.description}</div>
            <div class="g-skill-card-meta">
              <span class="g-skill-card-version">v{skill.version}</span>
              <span class="g-skill-card-type">{exec_type_label(skill.execution_type)}</span>
            </div>
            <div class="g-skill-card-stats">
              <div class="g-skill-stat">
                <span class="g-skill-stat-label">Executions</span>
                <span class="g-skill-stat-value">{skill.executions}</span>
              </div>
              <div class="g-skill-stat">
                <span class="g-skill-stat-label">Success rate</span>
                <span class="g-skill-stat-value">{success_rate_pct(skill)}%</span>
              </div>
            </div>
            <div class="g-success-bar-track">
              <div
                class="g-success-bar-fill"
                style={"width:#{success_rate_pct(skill)}%"}
              >
              </div>
            </div>
          </div>
        </.link>
      </div>
    </div>
    """
  end
end
