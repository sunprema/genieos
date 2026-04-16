defmodule GenieosWeb.SkillsLive.EdgeModal do
  use GenieosWeb, :live_component

  alias Genieos.Graph

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:step, fn -> 1 end)
      |> assign_new(:selected_adr_id, fn -> nil end)
      |> assign_new(:selected_edge_type, fn -> nil end)
      |> assign_new(:meta_params, fn -> %{} end)
      |> assign_new(:step_errors, fn -> [] end)
      |> assign_new(:adr_search, fn -> "" end)

    # Reset step when modal is opened
    socket =
      if assigns[:open] == true && !socket.assigns[:_was_open] do
        socket
        |> assign(:step, 1)
        |> assign(:selected_adr_id, nil)
        |> assign(:selected_edge_type, nil)
        |> assign(:meta_params, %{})
        |> assign(:step_errors, [])
        |> assign(:adr_search, "")
        |> assign(:_was_open, true)
      else
        if assigns[:open] == false do
          assign(socket, :_was_open, false)
        else
          socket
        end
      end

    {:ok, socket}
  end

  @impl true
  def handle_event("close", _params, socket) do
    send(self(), :close_edge_modal)
    {:noreply, socket}
  end

  def handle_event("search_adr", %{"q" => q}, socket) do
    {:noreply, assign(socket, :adr_search, q)}
  end

  def handle_event("select_adr", %{"id" => id}, socket) do
    {:noreply, assign(socket, selected_adr_id: id, step_errors: [])}
  end

  def handle_event("next_step", _params, socket) do
    case validate_step(socket.assigns.step, socket.assigns) do
      :ok ->
        {:noreply, assign(socket, step: socket.assigns.step + 1, step_errors: [])}

      {:error, errors} ->
        {:noreply, assign(socket, step_errors: errors)}
    end
  end

  def handle_event("prev_step", _params, socket) do
    {:noreply, assign(socket, step: max(1, socket.assigns.step - 1), step_errors: [])}
  end

  def handle_event("select_edge_type", %{"type" => type}, socket) do
    {:noreply,
     assign(socket,
       selected_edge_type: String.to_existing_atom(type),
       step_errors: [],
       meta_params: %{}
     )}
  end

  def handle_event("update_meta", meta_params, socket) do
    params = Map.drop(meta_params, ["_target", "_csrf_token"])
    {:noreply, assign(socket, meta_params: params)}
  end

  def handle_event("toggle_audit_field", %{"field" => field}, socket) do
    fields = get_in(socket.assigns.meta_params, ["fields"]) || []

    fields =
      if field in fields do
        List.delete(fields, field)
      else
        fields ++ [field]
      end

    {:noreply, assign(socket, meta_params: Map.put(socket.assigns.meta_params, "fields", fields))}
  end

  def handle_event("toggle_approver_role", %{"role" => role}, socket) do
    roles = get_in(socket.assigns.meta_params, ["approver_roles"]) || []

    roles =
      if role in roles do
        List.delete(roles, role)
      else
        roles ++ [role]
      end

    {:noreply,
     assign(socket,
       meta_params: Map.put(socket.assigns.meta_params, "approver_roles", roles)
     )}
  end

  def handle_event("create_edge", _params, socket) do
    case validate_step(3, socket.assigns) do
      :ok ->
        metadata = build_metadata(socket.assigns.selected_edge_type, socket.assigns.meta_params)

        attrs = %{
          source_id: socket.assigns.selected_adr_id,
          target_id: socket.assigns.skill.id,
          edge_type: socket.assigns.selected_edge_type,
          enforcement_active: false,
          metadata: metadata,
          created_by: "dashboard"
        }

        case Graph.create_edge(attrs, authorize?: false) do
          {:ok, edge} ->
            send(self(), {:edge_created, edge})
            {:noreply, assign(socket, step: 1, selected_adr_id: nil, step_errors: [])}

          {:error, reason} ->
            {:noreply,
             assign(socket, step_errors: [{"submit", "Could not create: #{inspect(reason)}"}])}
        end

      {:error, errors} ->
        {:noreply, assign(socket, step_errors: errors)}
    end
  end

  # --- private helpers ---

  defp validate_step(1, %{selected_adr_id: nil}),
    do: {:error, [{"adr", "Select a source ADR"}]}

  defp validate_step(1, _), do: :ok

  defp validate_step(2, %{selected_edge_type: nil}),
    do: {:error, [{"type", "Select an edge type"}]}

  defp validate_step(2, _), do: :ok

  defp validate_step(3, %{selected_edge_type: :precondition, meta_params: params}) do
    arg = params["argument_name"] || ""

    if String.trim(arg) == "" do
      {:error, [{"argument_name", "Argument name is required"}]}
    else
      :ok
    end
  end

  defp validate_step(3, _), do: :ok

  defp build_metadata(:precondition, params) do
    %{
      "argument_name" => params["argument_name"] || "",
      "argument_type" => params["argument_type"] || "string",
      "validation_expr" => params["validation_expr"]
    }
  end

  defp build_metadata(:constraint, params) do
    %{
      "assertion_module" => params["assertion_module"] || "",
      "assertion_fn" => params["assertion_fn"] || ""
    }
  end

  defp build_metadata(:audit, params) do
    %{
      "fields" => params["fields"] || [],
      "retention_days" =>
        case Integer.parse(params["retention_days"] || "") do
          {n, _} -> n
          :error -> nil
        end
    }
  end

  defp build_metadata(:approval, params) do
    %{
      "trigger_context" => params["trigger_context"] || "any",
      "approver_roles" => params["approver_roles"] || []
    }
  end

  defp build_metadata(_, params), do: params

  defp step_error(errors, field) do
    case Enum.find(errors, fn {f, _} -> f == field end) do
      {_, msg} -> msg
      nil -> nil
    end
  end

  defp filtered_adrs(adrs, "") when is_list(adrs), do: adrs

  defp filtered_adrs(adrs, search) when is_list(adrs) do
    q = String.downcase(search)

    Enum.filter(adrs, fn adr ->
      String.contains?(String.downcase(adr.title), q)
    end)
  end

  defp input_schema_args(skill) do
    case skill.input_schema do
      %{"properties" => props} when is_map(props) -> Map.keys(props)
      _ -> []
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <div :if={@open} class="g-modal-overlay" phx-click="close" phx-target={@myself}>
        <div class="g-modal" phx-click-away="" onclick="event.stopPropagation()">
          <div class="g-modal-header">
            <div class="g-modal-title">Add governance rule</div>
            <button
              type="button"
              class="g-modal-close"
              phx-click="close"
              phx-target={@myself}
            >
              ×
            </button>
          </div>

          <div class="g-modal-step-bar">
            <div :for={n <- 1..3} class={["g-modal-step", if(n <= @step, do: "reached")]}>
              <div class={[
                "g-modal-step-num",
                if(n < @step, do: "done"),
                if(n == @step, do: "active")
              ]}>
                <svg
                  :if={n < @step}
                  viewBox="0 0 16 16"
                  fill="none"
                  style="width:9px;height:9px"
                >
                  <path
                    d="M3 8l3.5 3.5L13 5"
                    stroke="currentColor"
                    stroke-width="2"
                    stroke-linecap="round"
                    stroke-linejoin="round"
                  />
                </svg>
                <span :if={n >= @step}>{n}</span>
              </div>
              <span class="g-modal-step-label">
                {Enum.at(["Source ADR", "Edge type", "Configure"], n - 1)}
              </span>
            </div>
          </div>

          <div class="g-modal-body">
            <%!-- Step 1: Select source ADR --%>
            <div :if={@step == 1}>
              <div class="g-field" style="margin-bottom:12px">
                <input
                  type="text"
                  class="g-input"
                  placeholder="Search accepted ADRs…"
                  value={@adr_search}
                  phx-keyup="search_adr"
                  phx-value-q=""
                  phx-target={@myself}
                  phx-debounce="200"
                  name="q"
                />
              </div>
              <div
                :if={step_error(@step_errors, "adr")}
                class="g-field-error"
                style="margin-bottom:8px"
              >
                {step_error(@step_errors, "adr")}
              </div>
              <div class="g-adr-select-list">
                <div
                  :for={adr <- filtered_adrs(@accepted_adrs, @adr_search)}
                  class={[
                    "g-adr-select-item",
                    if(@selected_adr_id == adr.id, do: "selected")
                  ]}
                  phx-click="select_adr"
                  phx-value-id={adr.id}
                  phx-target={@myself}
                >
                  <span class="g-adr-select-id">
                    ADR-{String.slice(adr.id, 0, 4) |> String.upcase()}
                  </span>
                  <span class="g-adr-select-title">{adr.title}</span>
                </div>
                <div :if={@accepted_adrs == []} class="g-empty-state" style="padding:20px">
                  No accepted ADRs available. Accept an ADR first to use it as a governance source.
                </div>
              </div>
            </div>

            <%!-- Step 2: Select edge type --%>
            <div :if={@step == 2}>
              <div
                :if={step_error(@step_errors, "type")}
                class="g-field-error"
                style="margin-bottom:8px"
              >
                {step_error(@step_errors, "type")}
              </div>
              <div class="g-edge-type-cards">
                <button
                  :for={
                    {type, label, desc} <- [
                      {:precondition, "Precondition",
                       "Blocks execution if a required argument is missing or invalid"},
                      {:constraint, "Constraint",
                       "Runs an assertion against the skill's output after execution"},
                      {:audit, "Audit", "Enriches the audit log with specified argument fields"},
                      {:approval, "Approval",
                       "Suspends execution pending human approval in specified environments"}
                    ]
                  }
                  type="button"
                  class={[
                    "g-edge-type-card",
                    "g-edge-type-card-#{type}",
                    if(@selected_edge_type == type, do: "selected")
                  ]}
                  phx-click="select_edge_type"
                  phx-value-type={type}
                  phx-target={@myself}
                >
                  <div class="g-edge-type-card-name">{label}</div>
                  <div class="g-edge-type-card-desc">{desc}</div>
                </button>
              </div>
            </div>

            <%!-- Step 3: Configure metadata --%>
            <div :if={@step == 3}>
              <%!-- Precondition --%>
              <div :if={@selected_edge_type == :precondition}>
                <div class="g-field">
                  <label class="g-field-label">
                    Argument name <span class="g-field-req">*</span>
                  </label>
                  <select
                    class="g-select"
                    name="argument_name"
                    phx-change="update_meta"
                    phx-target={@myself}
                  >
                    <option value="">Select argument…</option>
                    <option
                      :for={arg <- input_schema_args(@skill)}
                      value={arg}
                      selected={@meta_params["argument_name"] == arg}
                    >
                      {arg}
                    </option>
                  </select>
                  <div
                    :if={step_error(@step_errors, "argument_name")}
                    class="g-field-error"
                  >
                    {step_error(@step_errors, "argument_name")}
                  </div>
                </div>
                <div class="g-field">
                  <label class="g-field-label">Argument type</label>
                  <select
                    class="g-select"
                    name="argument_type"
                    phx-change="update_meta"
                    phx-target={@myself}
                  >
                    <option value="string">string</option>
                    <option value="integer">integer</option>
                    <option value="boolean">boolean</option>
                    <option value="map">map</option>
                  </select>
                </div>
                <div class="g-field">
                  <label class="g-field-label">
                    Validation expression
                    <span class="g-field-hint">
                      Optional Elixir expression, e.g. String.length(v) == 64
                    </span>
                  </label>
                  <input
                    type="text"
                    class="g-input"
                    name="validation_expr"
                    value={@meta_params["validation_expr"] || ""}
                    placeholder="String.length(v) == 64"
                    phx-change="update_meta"
                    phx-target={@myself}
                    phx-debounce="300"
                  />
                </div>
              </div>

              <%!-- Constraint --%>
              <div :if={@selected_edge_type == :constraint}>
                <div class="g-field">
                  <label class="g-field-label">Assertion module</label>
                  <input
                    type="text"
                    class="g-input"
                    name="assertion_module"
                    value={@meta_params["assertion_module"] || ""}
                    placeholder="Genieos.Assertions.Idempotency"
                    phx-change="update_meta"
                    phx-target={@myself}
                    phx-debounce="300"
                  />
                </div>
                <div class="g-field">
                  <label class="g-field-label">Assertion function</label>
                  <input
                    type="text"
                    class="g-input"
                    name="assertion_fn"
                    value={@meta_params["assertion_fn"] || ""}
                    placeholder="verify"
                    phx-change="update_meta"
                    phx-target={@myself}
                    phx-debounce="300"
                  />
                </div>
              </div>

              <%!-- Audit --%>
              <div :if={@selected_edge_type == :audit}>
                <div class="g-field">
                  <label class="g-field-label">Fields to log</label>
                  <div class="g-checkbox-group">
                    <label
                      :for={arg <- input_schema_args(@skill)}
                      class="g-checkbox-label"
                    >
                      <input
                        type="checkbox"
                        checked={arg in (@meta_params["fields"] || [])}
                        phx-click="toggle_audit_field"
                        phx-value-field={arg}
                        phx-target={@myself}
                      />
                      {arg}
                    </label>
                  </div>
                </div>
                <div class="g-field">
                  <label class="g-field-label">Retention days (optional)</label>
                  <input
                    type="number"
                    class="g-input"
                    name="retention_days"
                    value={@meta_params["retention_days"] || ""}
                    placeholder="30"
                    phx-change="update_meta"
                    phx-target={@myself}
                  />
                </div>
              </div>

              <%!-- Approval --%>
              <div :if={@selected_edge_type == :approval}>
                <div class="g-field">
                  <label class="g-field-label">Trigger context</label>
                  <select
                    class="g-select"
                    name="trigger_context"
                    phx-change="update_meta"
                    phx-target={@myself}
                  >
                    <option
                      value="production"
                      selected={@meta_params["trigger_context"] == "production"}
                    >
                      Production
                    </option>
                    <option value="staging" selected={@meta_params["trigger_context"] == "staging"}>
                      Staging
                    </option>
                    <option
                      value="any"
                      selected={
                        @meta_params["trigger_context"] == "any" || !@meta_params["trigger_context"]
                      }
                    >
                      Any environment
                    </option>
                  </select>
                </div>
                <div class="g-field">
                  <label class="g-field-label">Approver roles</label>
                  <div class="g-checkbox-group">
                    <label
                      :for={role <- ["senior_architect", "devops", "junior_patcher"]}
                      class="g-checkbox-label"
                    >
                      <input
                        type="checkbox"
                        checked={role in (@meta_params["approver_roles"] || [])}
                        phx-click="toggle_approver_role"
                        phx-value-role={role}
                        phx-target={@myself}
                      />
                      {role}
                    </label>
                  </div>
                </div>
              </div>

              <div
                :if={step_error(@step_errors, "submit")}
                class="g-field-error"
                style="margin-top:8px"
              >
                {step_error(@step_errors, "submit")}
              </div>
            </div>
          </div>

          <div class="g-modal-footer">
            <button
              :if={@step > 1}
              type="button"
              class="g-btn g-btn-ghost"
              phx-click="prev_step"
              phx-target={@myself}
            >
              Back
            </button>
            <div style="flex:1"></div>
            <button
              type="button"
              class="g-btn g-btn-ghost"
              phx-click="close"
              phx-target={@myself}
            >
              Cancel
            </button>
            <button
              :if={@step < 3}
              type="button"
              class="g-btn g-btn-primary"
              phx-click="next_step"
              phx-target={@myself}
            >
              Continue
            </button>
            <button
              :if={@step == 3}
              type="button"
              class="g-btn g-btn-primary"
              phx-click="create_edge"
              phx-target={@myself}
            >
              Create rule
            </button>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
