defmodule GenieosWeb.SkillsLive.New do
  use GenieosWeb, :live_view

  alias Genieos.Skills

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_scope, %{page: :skills})
      |> assign(:steps, 4)
      |> assign(:step, 1)
      |> assign(:params, %{
        "name" => "",
        "description" => "",
        "version" => "1.0.0",
        "risk" => "safe",
        "skill_type" => "execution",
        "execution_type" => "elixir",
        "input_schema" => "{\n  \"type\": \"object\",\n  \"properties\": {}\n}",
        "execution_body" => "",
        "timeout_ms" => "30000",
        "guidance" => ""
      })
      |> assign(:step_errors, [])
      |> assign(:schema_preview, [])
      |> assign(:schema_error, nil)
      |> assign(:guidance_html, nil)

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("continue", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))

    case validate_step(socket.assigns.step, params) do
      :ok ->
        next_step = next_step(socket.assigns.step, params)

        socket =
          socket
          |> assign(:params, params)
          |> assign(:step, next_step)
          |> assign(:step_errors, [])

        {:noreply, socket}

      {:error, errors} ->
        {:noreply, assign(socket, params: params, step_errors: errors)}
    end
  end

  def handle_event("back", _params, socket) do
    prev = prev_step(socket.assigns.step, socket.assigns.params)
    {:noreply, assign(socket, step: prev, step_errors: [])}
  end

  def handle_event("validate", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))
    guidance_html = render_guidance_preview(params["guidance"])
    {:noreply, assign(socket, params: params, guidance_html: guidance_html)}
  end

  def handle_event("parse_schema", %{"input_schema" => json}, socket) do
    params = Map.put(socket.assigns.params, "input_schema", json)

    case Jason.decode(json) do
      {:ok, %{"properties" => props}} when is_map(props) ->
        {:noreply,
         assign(socket,
           params: params,
           schema_preview: Map.keys(props),
           schema_error: nil
         )}

      {:ok, _} ->
        {:noreply, assign(socket, params: params, schema_preview: [], schema_error: nil)}

      {:error, _} ->
        {:noreply,
         assign(socket,
           params: params,
           schema_preview: [],
           schema_error: "Invalid JSON — please check your input"
         )}
    end
  end

  def handle_event("submit", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))

    skill_type = String.to_existing_atom(params["skill_type"] || "execution")

    attrs =
      if skill_type == :context do
        %{
          name: params["name"],
          description: params["description"],
          version: params["version"],
          risk: String.to_existing_atom(params["risk"] || "safe"),
          skill_type: :context,
          input_schema: %{"type" => "object", "properties" => %{}},
          guidance: nil_if_blank(params["guidance"])
        }
      else
        %{
          name: params["name"],
          description: params["description"],
          version: params["version"],
          risk: String.to_existing_atom(params["risk"] || "safe"),
          skill_type: :execution,
          execution_type: String.to_existing_atom(params["execution_type"] || "elixir"),
          input_schema: parse_schema_or_default(params["input_schema"]),
          execution_body: params["execution_body"],
          timeout_ms: parse_int(params["timeout_ms"], 30_000),
          guidance: nil_if_blank(params["guidance"])
        }
      end

    case Skills.create_skill(attrs, authorize?: false) do
      {:ok, skill} ->
        case Skills.submit_skill_for_review(skill, authorize?: false) do
          {:ok, skill_in_review} ->
            {:noreply,
             socket
             |> put_flash(:info, "Skill submitted for certification review.")
             |> push_navigate(to: ~p"/skills/#{skill_in_review.id}")}

          {:error, _} ->
            {:noreply,
             socket
             |> put_flash(:info, "Skill created.")
             |> push_navigate(to: ~p"/skills/#{skill.id}")}
        end

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not create: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_info(_msg, socket), do: {:noreply, socket}

  # --- private helpers ---

  defp flatten_params(params) do
    Map.drop(params, ["_target", "_csrf_token"])
  end

  defp validate_step(1, params) do
    errors =
      []
      |> add_error(String.trim(params["name"] || "") == "", "name", "Name is required")
      |> add_error(
        !Regex.match?(~r/^[a-z][a-z0-9_]*$/, params["name"] || ""),
        "name",
        "Must be snake_case"
      )
      |> add_error(
        String.trim(params["description"] || "") == "",
        "description",
        "Description is required"
      )
      |> add_error(
        !Regex.match?(~r/^\d+\.\d+\.\d+$/, params["version"] || ""),
        "version",
        "Must be semver (e.g. 1.0.0)"
      )

    # deduplicate name errors (both empty and pattern can fire for empty name)
    errors = Enum.uniq(errors)
    if errors == [], do: :ok, else: {:error, errors}
  end

  defp validate_step(2, %{"skill_type" => "context"} = params) do
    if String.trim(params["guidance"] || "") == "" do
      {:error, [{"guidance", "Guidance content is required for context skills"}]}
    else
      :ok
    end
  end

  defp validate_step(2, params) do
    case Jason.decode(params["input_schema"] || "{}") do
      {:ok, _} -> :ok
      {:error, _} -> {:error, [{"input_schema", "Invalid JSON"}]}
    end
  end

  defp validate_step(3, %{"skill_type" => "context"}), do: :ok

  defp validate_step(3, params) do
    if String.trim(params["execution_body"] || "") == "" do
      {:error, [{"execution_body", "Execution body is required"}]}
    else
      :ok
    end
  end

  defp validate_step(_step, _params), do: :ok

  defp add_error(errors, true, field, message), do: errors ++ [{field, message}]
  defp add_error(errors, false, _field, _message), do: errors

  defp field_error(errors, field) do
    case Enum.find(errors, fn {f, _} -> f == field end) do
      {_, msg} -> msg
      nil -> nil
    end
  end

  defp visible_steps("context"), do: [1, 2, 4]
  defp visible_steps(_), do: [1, 2, 3, 4]

  defp step_label(1, _), do: "Basics"
  defp step_label(2, "context"), do: "Guidance"
  defp step_label(2, _), do: "Schema & guidance"
  defp step_label(3, _), do: "Execution"
  defp step_label(4, _), do: "Review & submit"
  defp step_label(_, _), do: "Unknown"

  defp parse_schema_or_default(json) do
    case Jason.decode(json || "{}") do
      {:ok, parsed} -> parsed
      _ -> %{"type" => "object", "properties" => %{}}
    end
  end

  defp parse_int(str, default) do
    case Integer.parse(str || "") do
      {n, _} -> n
      :error -> default
    end
  end

  defp next_step(2, %{"skill_type" => "context"}), do: 4
  defp next_step(step, _params), do: step + 1

  defp prev_step(4, %{"skill_type" => "context"}), do: 2
  defp prev_step(step, _params), do: max(1, step - 1)

  defp nil_if_blank(str) when is_binary(str) do
    trimmed = String.trim(str)
    if trimmed == "", do: nil, else: trimmed
  end

  defp nil_if_blank(_), do: nil

  defp render_guidance_preview(nil), do: nil
  defp render_guidance_preview(""), do: nil

  defp render_guidance_preview(md) do
    case String.trim(md) do
      "" -> nil
      trimmed -> MDEx.to_html!(trimmed)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-body">
      <div class="g-breadcrumb">
        <.link navigate={~p"/skills"} class="g-crumb">Skills</.link>
        <span class="g-sep">›</span>
        <span class="g-crumb g-crumb-current">New skill</span>
      </div>

      <div class="g-page-title" style="margin-bottom:20px">New skill</div>

      <div class="g-step-bar">
        <div :for={n <- visible_steps(@params["skill_type"])} class="g-step">
          <div class={[
            "g-step-num",
            if(n < @step, do: "done"),
            if(n == @step, do: "active")
          ]}>
            <svg
              :if={n < @step}
              viewBox="0 0 16 16"
              fill="none"
              style="width:10px;height:10px"
            >
              <path
                d="M3 8l3.5 3.5L13 5"
                stroke="currentColor"
                stroke-width="1.8"
                stroke-linecap="round"
                stroke-linejoin="round"
              />
            </svg>
            <span :if={n >= @step}>{n}</span>
          </div>
          <div class="g-step-label">{step_label(n, @params["skill_type"])}</div>
        </div>
      </div>

      <form phx-submit={if @step == 4, do: "submit", else: "continue"} phx-change="validate">
        <div class="g-form-body">
          <div class="g-form-col">
            <%!-- Step 1: Basics --%>
            <div :if={@step == 1} class="g-form-card">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Basic information</div>
                <div class="g-form-card-sub">Give this skill a unique snake_case name.</div>
              </div>
              <div class="g-form-card-body">
                <div class="g-field">
                  <label class="g-field-label">
                    Name <span class="g-field-req">*</span>
                    <span class="g-field-hint">snake_case, e.g. deploy_to_staging</span>
                  </label>
                  <input
                    type="text"
                    name="name"
                    class={["g-input", if(field_error(@step_errors, "name"), do: "error")]}
                    value={@params["name"]}
                    placeholder="deploy_to_staging"
                    phx-debounce="300"
                  />
                  <div :if={field_error(@step_errors, "name")} class="g-field-error">
                    {field_error(@step_errors, "name")}
                  </div>
                </div>

                <div class="g-field">
                  <label class="g-field-label">
                    Description <span class="g-field-req">*</span>
                  </label>
                  <textarea
                    name="description"
                    class={["g-textarea", if(field_error(@step_errors, "description"), do: "error")]}
                    rows="3"
                    placeholder="Deploys the application to the staging environment…"
                    phx-debounce="300"
                  >{@params["description"]}</textarea>
                  <div :if={field_error(@step_errors, "description")} class="g-field-error">
                    {field_error(@step_errors, "description")}
                  </div>
                </div>

                <div class="g-field">
                  <label class="g-field-label">
                    Skill type
                    <span class="g-field-hint">
                      Execution skills run code; context skills provide guidance for agents
                    </span>
                  </label>
                  <select name="skill_type" class="g-select">
                    <option value="execution" selected={@params["skill_type"] == "execution"}>
                      Execution — runs code or HTTP
                    </option>
                    <option value="context" selected={@params["skill_type"] == "context"}>
                      Context — Markdown runbook / guidance doc
                    </option>
                  </select>
                </div>

                <div class="g-two-up">
                  <div class="g-field">
                    <label class="g-field-label">
                      Version <span class="g-field-req">*</span>
                    </label>
                    <input
                      type="text"
                      name="version"
                      class={["g-input", if(field_error(@step_errors, "version"), do: "error")]}
                      value={@params["version"]}
                      placeholder="1.0.0"
                      phx-debounce="300"
                    />
                    <div :if={field_error(@step_errors, "version")} class="g-field-error">
                      {field_error(@step_errors, "version")}
                    </div>
                  </div>

                  <div class="g-field">
                    <label class="g-field-label">Risk level</label>
                    <select name="risk" class="g-select">
                      <option value="safe" selected={@params["risk"] == "safe"}>Safe</option>
                      <option
                        value="destructive"
                        selected={@params["risk"] == "destructive"}
                      >
                        Destructive
                      </option>
                    </select>
                  </div>
                </div>
              </div>
            </div>

            <%!-- Step 2: Context — guidance only --%>
            <div :if={@step == 2 and @params["skill_type"] == "context"} class="g-form-card">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Guidance content</div>
                <div class="g-form-card-sub">
                  Write the Markdown runbook or guidance document that agents will read before acting.
                </div>
              </div>
              <div class="g-form-card-body">
                <div class="g-field">
                  <label class="g-field-label">
                    Guidance <span class="g-field-req">*</span>
                    <span class="g-field-hint">
                      Markdown — runbook, conventions, compliance rules
                    </span>
                  </label>
                  <textarea
                    name="guidance"
                    class={[
                      "g-textarea",
                      if(field_error(@step_errors, "guidance"), do: "error")
                    ]}
                    rows="16"
                    placeholder="## Purpose\n\nDescribe what this context document covers.\n\n## When required\n\nAgents must read this before…\n\n## Rules\n\n- Always…\n- Never…"
                    phx-debounce="400"
                  >{@params["guidance"]}</textarea>
                  <div :if={field_error(@step_errors, "guidance")} class="g-field-error">
                    {field_error(@step_errors, "guidance")}
                  </div>
                </div>
              </div>
            </div>

            <%!-- Step 2: Execution — Input schema + optional guidance --%>
            <div :if={@step == 2 and @params["skill_type"] != "context"} class="g-form-card">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Schema & guidance</div>
                <div class="g-form-card-sub">
                  Define the input schema and write optional Markdown guidance for agents.
                </div>
              </div>
              <div class="g-form-card-body">
                <div class="g-field">
                  <label class="g-field-label">JSON Schema</label>
                  <textarea
                    name="input_schema"
                    class={["g-textarea g-textarea-mono", if(@schema_error, do: "error")]}
                    rows="8"
                    phx-blur="parse_schema"
                    phx-value-input_schema={@params["input_schema"]}
                    phx-debounce="blur"
                  >{@params["input_schema"]}</textarea>
                  <div :if={@schema_error} class="g-field-error">{@schema_error}</div>
                </div>

                <div :if={@schema_preview != []} class="g-info-box">
                  <div class="g-info-box-title">Arguments detected</div>
                  <div class="g-info-box-body">
                    {Enum.join(@schema_preview, ", ")}
                  </div>
                </div>

                <div class="g-field" style="margin-top:20px">
                  <label class="g-field-label">
                    Guidance
                    <span class="g-field-hint">
                      Markdown — when to use this skill, gotchas, examples
                    </span>
                  </label>
                  <textarea
                    name="guidance"
                    class="g-textarea"
                    rows="8"
                    placeholder="## When to use\n\nUse this skill when…\n\n## Gotchas\n\n- Make sure…"
                    phx-debounce="400"
                  >{@params["guidance"]}</textarea>
                </div>
              </div>
            </div>

            <%!-- Step 3: Execution --%>
            <div :if={@step == 3} class="g-form-card">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Execution</div>
                <div class="g-form-card-sub">
                  Choose how this skill runs and provide the implementation body.
                </div>
              </div>
              <div class="g-form-card-body">
                <div class="g-field">
                  <label class="g-field-label">Execution type</label>
                  <div class="g-exec-type-cards">
                    <button
                      :for={
                        {type, label, desc} <- [
                          {"elixir", "Elixir", "Execute a quoted Elixir expression"},
                          {"shell", "Shell", "Run a shell command in a sandboxed environment"},
                          {"http", "HTTP", "Make an outbound HTTP request"}
                        ]
                      }
                      type="button"
                      class={[
                        "g-exec-type-card",
                        if(@params["execution_type"] == type, do: "selected")
                      ]}
                      phx-click="validate"
                      phx-value-execution_type={type}
                    >
                      <div class="g-exec-type-label">{label}</div>
                      <div class="g-exec-type-desc">{desc}</div>
                    </button>
                  </div>
                </div>

                <div class="g-field">
                  <label class="g-field-label">
                    Execution body <span class="g-field-req">*</span>
                  </label>
                  <textarea
                    name="execution_body"
                    class={[
                      "g-textarea g-textarea-mono",
                      if(field_error(@step_errors, "execution_body"), do: "error")
                    ]}
                    rows="8"
                    placeholder={
                      case @params["execution_type"] do
                        "shell" -> "echo \"Hello from ${name}\""
                        "http" -> "{:get, \"https://api.example.com/deploy\", []}"
                        _ -> ":ok"
                      end
                    }
                    phx-debounce="300"
                  >{@params["execution_body"]}</textarea>
                  <div :if={field_error(@step_errors, "execution_body")} class="g-field-error">
                    {field_error(@step_errors, "execution_body")}
                  </div>
                </div>

                <div class="g-field">
                  <label class="g-field-label">Timeout (ms)</label>
                  <input
                    type="number"
                    name="timeout_ms"
                    class="g-input"
                    value={@params["timeout_ms"]}
                    placeholder="30000"
                    phx-debounce="300"
                  />
                </div>
              </div>
            </div>

            <%!-- Step 4: Review --%>
            <div :if={@step == 4} class="g-form-card">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Review & submit</div>
                <div class="g-form-card-sub">
                  Review the skill before submitting for certification.
                </div>
              </div>
              <div class="g-form-card-body">
                <div class="g-review-row">
                  <span class="g-review-label">Name</span>
                  <span class="g-mono">{@params["name"]}</span>
                </div>
                <div class="g-review-row">
                  <span class="g-review-label">Version</span>
                  <span>{@params["version"]}</span>
                </div>
                <div class="g-review-row">
                  <span class="g-review-label">Risk</span>
                  <span class={"g-badge g-badge-risk-#{@params["risk"]}"}>{@params["risk"]}</span>
                </div>
                <div class="g-review-row">
                  <span class="g-review-label">Skill type</span>
                  <span>{@params["skill_type"]}</span>
                </div>
                <div :if={@params["skill_type"] != "context"} class="g-review-row">
                  <span class="g-review-label">Execution type</span>
                  <span>{@params["execution_type"]}</span>
                </div>
                <div class="g-review-row" style="align-items:flex-start">
                  <span class="g-review-label">Description</span>
                  <span style="flex:1">{@params["description"]}</span>
                </div>
                <div class="g-info-box" style="margin-top:16px">
                  Submitting will place this skill in <strong>review</strong> status.
                  A senior architect or devops engineer must certify it before agents can call it.
                </div>
              </div>
            </div>
          </div>

          <%!-- Right column: schema/execution preview --%>
          <div class="g-preview-col">
            <div class="g-preview-card">
              <div class="g-preview-header">
                <span class="g-preview-label">Preview</span>
                <span class={"g-badge g-badge-risk-#{@params["risk"]}"}>
                  {@params["risk"]}
                </span>
              </div>
              <div class="g-preview-body">
                <div class="g-preview-title">
                  {if @params["name"] != "", do: @params["name"], else: "untitled_skill"}
                </div>
                <div :if={@params["description"] != ""} class="g-preview-section">
                  <div class="g-preview-section-label">Description</div>
                  <div class="g-preview-section-body">{@params["description"]}</div>
                </div>
                <div :if={@schema_preview != []} class="g-preview-section">
                  <div class="g-preview-section-label">Arguments</div>
                  <div class="g-preview-section-body">
                    <span :for={arg <- @schema_preview} class="g-tag-pill">{arg}</span>
                  </div>
                </div>
                <div :if={@guidance_html} class="g-preview-section">
                  <div class="g-preview-section-label">Guidance preview</div>
                  <div class="g-prose g-prose-sm">{Phoenix.HTML.raw(@guidance_html)}</div>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div class="g-footer-bar">
          <div class="g-footer-left">
            <span style="font-size:12px;color:var(--g-text-tertiary)">
              Step {Enum.find_index(visible_steps(@params["skill_type"]), &(&1 == @step)) + 1} of {length(
                visible_steps(@params["skill_type"])
              )}
            </span>
          </div>
          <div class="g-footer-right">
            <button :if={@step > 1} type="button" phx-click="back" class="g-btn g-btn-ghost">
              Back
            </button>
            <.link navigate={~p"/skills"} class="g-btn g-btn-ghost">Cancel</.link>
            <button type="submit" class="g-btn g-btn-primary">
              {if @step == 4, do: "Submit for review", else: "Continue"}
            </button>
          </div>
        </div>
      </form>
    </div>
    """
  end
end
