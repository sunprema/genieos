defmodule GenieosWeb.DebuggerLive do
  @moduledoc """
  Governance Debugger — simulates `genieos/execute_skill` without actually running
  the skill. Shows every governance step: edge fetch, precondition evaluation,
  approval check, and constraint registration.
  """

  use GenieosWeb, :live_view

  require Ash.Query

  @roles [
    {"Senior Architect", :senior_architect},
    {"Junior Patcher", :junior_patcher},
    {"Code Reviewer", :code_reviewer},
    {"DevOps", :devops}
  ]

  @impl true
  def mount(_params, _session, socket) do
    skills = load_certified_skills()

    {:ok,
     socket
     |> assign(:current_scope, %{page: :debugger})
     |> assign(:skills, skills)
     |> assign(:selected_skill, nil)
     |> assign(:role, :senior_architect)
     |> assign(:environment, "")
     |> assign(:arguments, %{})
     |> assign(:trace, nil)
     |> assign(:running, false)}
  end

  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("select_skill", %{"skill_id" => skill_id}, socket) do
    skill = Enum.find(socket.assigns.skills, &(&1.id == skill_id))

    {:noreply,
     socket
     |> assign(:selected_skill, skill)
     |> assign(:arguments, %{})
     |> assign(:trace, nil)}
  end

  def handle_event("update_role", %{"role" => role}, socket) do
    {:noreply, assign(socket, :role, String.to_existing_atom(role))}
  end

  def handle_event("update_environment", %{"environment" => env}, socket) do
    {:noreply, assign(socket, :environment, env)}
  end

  def handle_event("update_argument", %{"_target" => [field_name]} = params, socket) do
    name = String.replace_prefix(field_name, "arg_", "")
    value = Map.get(params, field_name, "")
    arguments = Map.put(socket.assigns.arguments, name, value)
    {:noreply, assign(socket, :arguments, arguments)}
  end

  def handle_event("run", _params, socket) do
    skill = socket.assigns.selected_skill

    if is_nil(skill) do
      {:noreply, socket}
    else
      context =
        if socket.assigns.environment != "",
          do: %{"environment" => socket.assigns.environment},
          else: %{}

      pid = self()

      Task.start(fn ->
        result =
          Genieos.MCP.Handlers.ExecuteSkill.dry_run(
            skill.id,
            socket.assigns.role,
            socket.assigns.arguments,
            context
          )

        send(pid, {:dry_run_result, result})
      end)

      {:noreply, assign(socket, :running, true)}
    end
  end

  def handle_event("clear", _params, socket) do
    {:noreply, assign(socket, :trace, nil)}
  end

  @impl true
  def handle_info({:dry_run_result, {:ok, trace}}, socket) do
    {:noreply, socket |> assign(:trace, trace) |> assign(:running, false)}
  end

  def handle_info({:dry_run_result, _}, socket) do
    {:noreply, assign(socket, :running, false)}
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :roles, @roles)

    ~H"""
    <div class="g-topbar">
      <div>
        <span class="g-topbar-title">Governance Debugger</span>
        <span class="g-topbar-sub">
          Simulate skill execution through the governance engine without running the skill
        </span>
      </div>
    </div>

    <div class="g-body">
      <div class="g-debugger-layout">
        <%!-- ── Left: simulation form ─────────────────────────────────────── --%>
        <div class="g-debugger-form-panel">
          <div class="g-panel-header" style="padding: 16px 16px 0;">
            <span class="g-panel-title">Simulation inputs</span>
          </div>
          <form>
            <div class="g-debugger-form-body">
              <%!-- Skill picker --%>
              <div class="g-field">
                <label class="g-field-label">Skill</label>
                <select
                  class="g-select"
                  name="skill_id"
                  phx-change="select_skill"
                >
                  <option value="">— select a certified skill —</option>
                  <option
                    :for={skill <- @skills}
                    value={skill.id}
                    selected={@selected_skill && @selected_skill.id == skill.id}
                  >
                    {skill.name} · {skill.version}
                  </option>
                </select>
                <div :if={@selected_skill} class="g-debugger-skill-meta">
                  <.g_badge status={@selected_skill.risk} />
                  <.g_badge status={@selected_skill.status} />
                  <span class="g-debugger-skill-desc">{@selected_skill.description}</span>
                </div>
              </div>

              <%!-- Agent role picker --%>
              <div class="g-field">
                <label class="g-field-label">Agent role</label>
                <select class="g-select" name="role" phx-change="update_role">
                  <option
                    :for={{label, value} <- @roles}
                    value={value}
                    selected={@role == value}
                  >
                    {label}
                  </option>
                </select>
              </div>

              <%!-- Context environment --%>
              <div class="g-field">
                <label class="g-field-label">Context: environment</label>
                <input
                  type="text"
                  class="g-input"
                  name="environment"
                  value={@environment}
                  placeholder="e.g. production, staging (leave empty for no context)"
                  phx-change="update_environment"
                  phx-debounce="300"
                />
                <span class="g-field-hint">
                  Used to trigger approval edges with a matching context
                </span>
              </div>

              <%!-- Dynamic argument inputs from skill's input_schema --%>
              <div :if={@selected_skill && has_properties?(@selected_skill.input_schema)}>
                <div class="g-debugger-args-header">Arguments</div>
                <div
                  :for={{name, schema} <- get_properties(@selected_skill.input_schema)}
                  class="g-field"
                >
                  <label class="g-field-label">
                    <span class="g-mono">{name}</span>
                    <span class="g-debugger-type-hint">{schema["type"] || "string"}</span>
                    <span
                      :if={name in get_required(@selected_skill.input_schema)}
                      class="g-field-req"
                    >
                      *
                    </span>
                  </label>
                  <input
                    type="text"
                    class="g-input"
                    name={"arg_#{name}"}
                    value={Map.get(@arguments, name, "")}
                    placeholder={schema["description"] || ""}
                    phx-change="update_argument"
                    phx-value-name={name}
                    phx-debounce="200"
                  />
                </div>
              </div>

              <div
                :if={@selected_skill && not has_properties?(@selected_skill.input_schema)}
                class="g-debugger-no-args"
              >
                This skill takes no arguments.
              </div>

              <div class="g-debugger-form-actions">
                <button
                  type="button"
                  class={["g-btn g-btn-primary", @running && "g-btn-loading"]}
                  phx-click="run"
                  disabled={is_nil(@selected_skill) || @running}
                >
                  {if @running, do: "Running…", else: "Run simulation"}
                </button>
                <button
                  :if={@trace}
                  type="button"
                  class="g-btn"
                  phx-click="clear"
                >
                  Clear
                </button>
              </div>
            </div>
          </form>
        </div>

        <%!-- ── Right: trace output ──────────────────────────────────────── --%>
        <div class="g-debugger-trace-panel">
          <%!-- Empty state --%>
          <div :if={is_nil(@trace) && not @running} class="g-debugger-empty">
            <div class="g-debugger-empty-icon">
              <svg viewBox="0 0 32 32" fill="none" width="32" height="32">
                <circle cx="16" cy="16" r="14" stroke="currentColor" stroke-width="1.5" />
                <path
                  d="M10 16l4 4 8-8"
                  stroke="currentColor"
                  stroke-width="1.5"
                  stroke-linecap="round"
                  stroke-linejoin="round"
                />
              </svg>
            </div>
            <div class="g-debugger-empty-title">No simulation yet</div>
            <div class="g-debugger-empty-body">
              Select a skill and configure inputs, then run a simulation to trace the governance enforcement steps.
            </div>
          </div>

          <%!-- Running indicator --%>
          <div :if={@running} class="g-debugger-empty">
            <div class="g-debugger-running-pulse"></div>
            <div class="g-debugger-empty-title">Running simulation…</div>
          </div>

          <%!-- Trace results --%>
          <div :if={@trace && not @running}>
            <%!-- Outcome banner --%>
            <div class={["g-debugger-outcome", outcome_class(@trace.outcome)]}>
              <span class="g-debugger-outcome-icon">{outcome_icon(@trace.outcome)}</span>
              <div>
                <div class="g-debugger-outcome-label">{outcome_label(@trace.outcome)}</div>
                <div class="g-debugger-outcome-detail">
                  {outcome_detail(@trace)}
                </div>
              </div>
            </div>

            <%!-- Block detail box --%>
            <div :if={@trace.block_data} class="g-debugger-block-box">
              <div class="g-debugger-block-header">
                <span class="g-mono">{@trace.block_data.blocked_by}</span>
                <span class="g-debugger-block-title">{@trace.block_data.adr_title}</span>
              </div>
              <div :if={@trace.block_data.adr_rationale != ""} class="g-debugger-block-rationale">
                {@trace.block_data.adr_rationale}
              </div>
              <div :if={@trace.block_data.missing_argument} class="g-debugger-block-field">
                <span class="g-debugger-block-field-label">Missing argument</span>
                <code class="g-debugger-code">{@trace.block_data.missing_argument}</code>
              </div>
              <div :if={@trace.block_data.validation_rule} class="g-debugger-block-field">
                <span class="g-debugger-block-field-label">Validation rule</span>
                <code class="g-debugger-code">{@trace.block_data.validation_rule}</code>
              </div>
            </div>

            <%!-- Approval detail box --%>
            <div :if={@trace.approval_data} class="g-debugger-approval-box">
              <div class="g-debugger-block-header">
                <span class="g-mono">{@trace.approval_data.governing_adr}</span>
                <span class="g-debugger-block-title">{@trace.approval_data.adr_title}</span>
              </div>
              <div class="g-debugger-block-field">
                <span class="g-debugger-block-field-label">Required approvers</span>
                <div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:4px;">
                  <span
                    :for={role <- @trace.approval_data.approver_roles}
                    class="g-tag-pill"
                  >
                    {role}
                  </span>
                </div>
              </div>
            </div>

            <%!-- Step trace --%>
            <div class="g-debugger-steps">
              <div class="g-debugger-steps-header">Enforcement trace</div>
              <div :for={step <- @trace.steps} class={["g-debugger-step", step_class(step.status)]}>
                <div class="g-debugger-step-icon">{step_icon(step.status)}</div>
                <div class="g-debugger-step-body">
                  <div class="g-debugger-step-label">{step.label}</div>
                  <div class="g-debugger-step-detail">
                    {render_step_detail(step)}
                  </div>

                  <%!-- Precondition sub-results --%>
                  <div
                    :if={step.step == :preconditions && step.detail.results != []}
                    class="g-debugger-precond-list"
                  >
                    <div
                      :for={r <- step.detail.results}
                      class={["g-debugger-precond-row", r.status == :fail && "fail"]}
                    >
                      <span class="g-debugger-precond-icon">
                        {if r.status == :pass, do: "✓", else: "✗"}
                      </span>
                      <span class="g-mono">{r.argument_name}</span>
                      <span :if={r.value_provided} class="g-debugger-precond-val">
                        = <code class="g-debugger-code">{truncate_value(r.value_provided)}</code>
                      </span>
                      <span :if={is_nil(r.value_provided)} class="g-debugger-precond-missing">
                        not provided
                      </span>
                      <span :if={r.validation_expr} class="g-debugger-precond-expr">
                        rule: <code class="g-debugger-code">{r.validation_expr}</code>
                      </span>
                    </div>
                  </div>
                </div>
                <span class={["g-debugger-step-badge", step_badge_class(step.status)]}>
                  {step_badge_label(step.status)}
                </span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  # ── Private: data helpers ──────────────────────────────────────────────────

  defp load_certified_skills do
    Genieos.Skills.Skill
    |> Ash.Query.filter(status == :certified)
    |> Ash.Query.sort(name: :asc)
    |> Ash.read!(authorize?: false)
  end

  defp has_properties?(nil), do: false
  defp has_properties?(%{"properties" => props}) when map_size(props) > 0, do: true
  defp has_properties?(_), do: false

  defp get_properties(%{"properties" => props}), do: props
  defp get_properties(_), do: %{}

  defp get_required(%{"required" => r}) when is_list(r), do: r
  defp get_required(_), do: []

  # ── Private: rendering helpers ─────────────────────────────────────────────

  defp outcome_class(:would_execute), do: "outcome-pass"
  defp outcome_class(:pending_approval), do: "outcome-approval"
  defp outcome_class(:blocked), do: "outcome-blocked"
  defp outcome_class(:forbidden), do: "outcome-blocked"
  defp outcome_class(:not_found), do: "outcome-blocked"

  defp outcome_icon(:would_execute), do: "✓"
  defp outcome_icon(:pending_approval), do: "⏸"
  defp outcome_icon(:blocked), do: "✗"
  defp outcome_icon(:forbidden), do: "✗"
  defp outcome_icon(:not_found), do: "✗"

  defp outcome_label(:would_execute), do: "Would execute"
  defp outcome_label(:pending_approval), do: "Would require approval"
  defp outcome_label(:blocked), do: "Blocked by governance"
  defp outcome_label(:forbidden), do: "Role not permitted"
  defp outcome_label(:not_found), do: "Skill not found"

  defp outcome_detail(%{outcome: :would_execute}),
    do: "All governance checks passed. Execution would proceed."

  defp outcome_detail(%{outcome: :pending_approval, approval_data: data}) when not is_nil(data),
    do: "Approval required from: #{Enum.join(data.approver_roles, ", ")}"

  defp outcome_detail(%{outcome: :blocked, block_data: data}) when not is_nil(data),
    do: "Blocked by #{data.blocked_by}: #{data.adr_title}"

  defp outcome_detail(%{outcome: :forbidden}),
    do: "junior_patcher role cannot execute destructive skills."

  defp outcome_detail(%{outcome: :not_found}),
    do: "The selected skill was not found or is not certified."

  defp outcome_detail(_), do: ""

  defp step_class(:pass), do: "step-pass"
  defp step_class(:fail), do: "step-fail"
  defp step_class(:triggered), do: "step-triggered"
  defp step_class(:info), do: "step-info"

  defp step_icon(:pass), do: "✓"
  defp step_icon(:fail), do: "✗"
  defp step_icon(:triggered), do: "⏸"
  defp step_icon(:info), do: "ℹ"

  defp step_badge_label(:pass), do: "passed"
  defp step_badge_label(:fail), do: "failed"
  defp step_badge_label(:triggered), do: "triggered"
  defp step_badge_label(:info), do: "info"

  defp step_badge_class(:pass), do: "step-badge-pass"
  defp step_badge_class(:fail), do: "step-badge-fail"
  defp step_badge_class(:triggered), do: "step-badge-triggered"
  defp step_badge_class(:info), do: "step-badge-info"

  defp render_step_detail(%{step: :skill_lookup, status: :pass, detail: d}),
    do: "#{d.name} #{d.version} · #{d.risk}"

  defp render_step_detail(%{step: :skill_lookup, status: :fail, detail: d}), do: d.reason

  defp render_step_detail(%{step: :role_check, detail: d}),
    do: "#{d.role} · #{d.note}"

  defp render_step_detail(%{step: :edge_fetch, detail: d}) when d.edge_count == 0,
    do: "No active governance edges — all checks skipped."

  defp render_step_detail(%{step: :edge_fetch, detail: d}) do
    type_summary =
      d.by_type
      |> Enum.map(fn {type, count} -> "#{count} #{type}" end)
      |> Enum.join(", ")

    "#{d.edge_count} active #{if d.edge_count == 1, do: "edge", else: "edges"}: #{type_summary}"
  end

  defp render_step_detail(%{step: :preconditions, detail: %{checked: 0}}),
    do: "No precondition edges."

  defp render_step_detail(%{step: :preconditions, detail: d}),
    do: "#{d.checked} #{if d.checked == 1, do: "precondition", else: "preconditions"} checked."

  defp render_step_detail(%{step: :approval_check, status: :pass, detail: d}) do
    if d.approval_edges == 0,
      do: "No approval edges.",
      else:
        "#{d.approval_edges} approval #{if d.approval_edges == 1, do: "edge", else: "edges"} — none triggered for this context."
  end

  defp render_step_detail(%{step: :approval_check, status: :triggered, detail: d}),
    do: "Triggered by #{d.governing_adr}: #{d.adr_title}"

  defp render_step_detail(%{step: :constraint_registration, detail: d}) do
    if d.count == 0,
      do: "No post-execution constraints registered.",
      else:
        "#{d.count} constraint #{if d.count == 1, do: "assertion", else: "assertions"} would be registered."
  end

  defp render_step_detail(_), do: ""

  defp truncate_value(v) when is_binary(v) and byte_size(v) > 40,
    do: "#{String.slice(v, 0, 40)}…"

  defp truncate_value(v), do: to_string(v)
end
