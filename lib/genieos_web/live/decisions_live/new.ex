defmodule GenieosWeb.DecisionsLive.New do
  use GenieosWeb, :live_view

  alias Genieos.Decisions

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_scope, %{page: :decisions})
      |> assign(:steps, 4)
      |> assign(:step, 1)
      |> assign(:params, %{
        "title" => "",
        "status" => "proposed",
        "module" => "",
        "author" => "",
        "tags" => [],
        "locked" => false,
        "decision_statement" => "",
        "rationale" => "",
        "alternatives_considered" => "",
        "positive_consequences" => "",
        "negative_consequences" => ""
      })
      |> assign(:step_errors, [])
      |> assign(:conflicts, [])

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("continue", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))

    case validate_step(socket.assigns.step, params) do
      :ok ->
        socket =
          socket
          |> assign(:params, params)
          |> assign(:step, socket.assigns.step + 1)
          |> assign(:step_errors, [])

        {:noreply, socket}

      {:error, errors} ->
        {:noreply, assign(socket, params: params, step_errors: errors)}
    end
  end

  def handle_event("back", _params, socket) do
    step = max(1, socket.assigns.step - 1)
    {:noreply, assign(socket, step: step, step_errors: [])}
  end

  def handle_event("validate", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))
    socket = assign(socket, :params, params)

    if socket.assigns.step == 2 do
      pid = self()

      Task.start(fn ->
        try do
          conflicts =
            Genieos.Search.conflict_check(%{
              title: params["title"],
              decision_statement: params["decision_statement"]
            })

          send(pid, {:conflict_result, conflicts})
        rescue
          _ -> send(pid, {:conflict_result, []})
        end
      end)
    end

    {:noreply, socket}
  end

  def handle_event("add_tag", %{"value" => tag}, socket) do
    tag = String.trim(tag)

    if tag != "" && tag not in socket.assigns.params["tags"] do
      tags = socket.assigns.params["tags"] ++ [tag]
      {:noreply, assign(socket, :params, Map.put(socket.assigns.params, "tags", tags))}
    else
      {:noreply, socket}
    end
  end

  def handle_event("remove_tag", %{"tag" => tag}, socket) do
    tags = Enum.reject(socket.assigns.params["tags"], &(&1 == tag))
    {:noreply, assign(socket, :params, Map.put(socket.assigns.params, "tags", tags))}
  end

  def handle_event("toggle_locked", _params, socket) do
    locked = !socket.assigns.params["locked"]
    {:noreply, assign(socket, :params, Map.put(socket.assigns.params, "locked", locked))}
  end

  def handle_event("submit", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))

    attrs = %{
      title: params["title"],
      status: String.to_existing_atom(params["status"] || "proposed"),
      module: params["module"],
      author: params["author"],
      tags: params["tags"] || [],
      locked: params["locked"] || false,
      decision_statement: params["decision_statement"],
      rationale: params["rationale"],
      alternatives_considered: params["alternatives_considered"],
      positive_consequences: params["positive_consequences"],
      negative_consequences: params["negative_consequences"]
    }

    case Decisions.create_adr(attrs, authorize?: false) do
      {:ok, adr} ->
        {:noreply,
         socket
         |> put_flash(:info, "Decision created.")
         |> push_navigate(to: ~p"/decisions/#{adr.id}")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not create: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_info({:conflict_result, conflicts}, socket) do
    {:noreply, assign(socket, :conflicts, conflicts)}
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  # --- private helpers ---

  defp flatten_params(params) do
    Map.drop(params, ["_target", "_csrf_token"])
  end

  defp validate_step(1, params) do
    errors =
      []
      |> add_error(params["title"] == "", "title", "Title is required")
      |> add_error(params["author"] == "", "author", "Author is required")

    if errors == [], do: :ok, else: {:error, errors}
  end

  defp validate_step(2, params) do
    errors =
      []
      |> add_error(
        params["decision_statement"] == "",
        "decision_statement",
        "Decision statement is required"
      )
      |> add_error(params["rationale"] == "", "rationale", "Rationale is required")

    if errors == [], do: :ok, else: {:error, errors}
  end

  defp validate_step(_step, _params), do: :ok

  defp add_error(errors, true, field, message), do: errors ++ [{field, message}]
  defp add_error(errors, false, _field, _message), do: errors

  defp step_label(1), do: "Basics"
  defp step_label(2), do: "Decision & rationale"
  defp step_label(3), do: "Consequences"
  defp step_label(4), do: "Review & submit"

  defp field_error(errors, field) do
    case Enum.find(errors, fn {f, _} -> f == field end) do
      {_, msg} -> msg
      nil -> nil
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-breadcrumb">
      <.link navigate={~p"/decisions"} class="g-crumb">Decisions</.link>
      <span class="g-sep">›</span>
      <span class="g-crumb g-crumb-current">New decision</span>
    </div>

    <div class="g-page-title" style="margin-bottom:20px">New architectural decision</div>

    <div class="g-step-bar">
      <div :for={n <- 1..@steps} class="g-step">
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
        <div class="g-step-label">{step_label(n)}</div>
      </div>
    </div>

    <form phx-submit={if @step < @steps, do: "continue", else: "submit"} phx-change="validate">
      <div class="g-form-body">
        <div class="g-form-col">
          <%!-- Step 1: Basics --%>
          <div :if={@step == 1} class="g-form-card">
            <div class="g-form-card-header">
              <div class="g-form-card-title">Basic information</div>
              <div class="g-form-card-sub">
                Give this decision a clear, descriptive title and identify the author.
              </div>
            </div>
            <div class="g-form-card-body">
              <div class="g-field">
                <label class="g-field-label">
                  Title <span class="g-field-req">*</span>
                </label>
                <input
                  type="text"
                  name="title"
                  class={["g-input", if(field_error(@step_errors, "title"), do: "error")]}
                  value={@params["title"]}
                  placeholder="e.g. Use Ash for all data access"
                  phx-debounce="300"
                />
                <div :if={field_error(@step_errors, "title")} class="g-field-error">
                  {field_error(@step_errors, "title")}
                </div>
              </div>

              <div class="g-two-up">
                <div class="g-field">
                  <label class="g-field-label">Module / area</label>
                  <input
                    type="text"
                    name="module"
                    class="g-input"
                    value={@params["module"]}
                    placeholder="e.g. data_layer"
                    phx-debounce="300"
                  />
                </div>
                <div class="g-field">
                  <label class="g-field-label">
                    Author <span class="g-field-req">*</span>
                  </label>
                  <input
                    type="text"
                    name="author"
                    class={["g-input", if(field_error(@step_errors, "author"), do: "error")]}
                    value={@params["author"]}
                    placeholder="e.g. alice"
                    phx-debounce="300"
                  />
                  <div :if={field_error(@step_errors, "author")} class="g-field-error">
                    {field_error(@step_errors, "author")}
                  </div>
                </div>
              </div>

              <div class="g-field">
                <label class="g-field-label">Tags</label>
                <.g_tag_input tags={@params["tags"]} />
              </div>

              <div class="g-field">
                <label class="g-field-label">Status</label>
                <select name="status" class="g-select">
                  <option value="proposed" selected={@params["status"] == "proposed"}>
                    Proposed
                  </option>
                  <option value="accepted" selected={@params["status"] == "accepted"}>
                    Accepted
                  </option>
                </select>
              </div>

              <div class="g-field">
                <label class="g-field-label">
                  Lock decision
                  <span class="g-field-hint">Locked decisions cannot be edited until unlocked.</span>
                </label>
                <div class="g-toggle-wrap">
                  <button
                    type="button"
                    class={["g-toggle", if(@params["locked"], do: "on")]}
                    phx-click="toggle_locked"
                  >
                    <div class="g-toggle-slider"></div>
                  </button>
                  <span style="font-size:13px;color:var(--g-text-secondary)">
                    {if @params["locked"], do: "Locked", else: "Unlocked"}
                  </span>
                </div>
              </div>
            </div>
          </div>

          <%!-- Step 2: Decision & rationale --%>
          <div :if={@step == 2} class="g-form-card">
            <div class="g-form-card-header">
              <div class="g-form-card-title">Decision & rationale</div>
              <div class="g-form-card-sub">
                State the decision clearly and explain why it was made.
              </div>
            </div>
            <div class="g-form-card-body">
              <div class="g-field">
                <label class="g-field-label">
                  Decision statement <span class="g-field-req">*</span>
                </label>
                <textarea
                  name="decision_statement"
                  class={[
                    "g-textarea",
                    if(field_error(@step_errors, "decision_statement"), do: "error")
                  ]}
                  rows="4"
                  placeholder="We will use Ash Framework for all data access…"
                  phx-debounce="500"
                >{@params["decision_statement"]}</textarea>
                <div :if={field_error(@step_errors, "decision_statement")} class="g-field-error">
                  {field_error(@step_errors, "decision_statement")}
                </div>
              </div>

              <.g_conflict_checker conflicts={@conflicts} />

              <div class="g-field">
                <label class="g-field-label">
                  Rationale <span class="g-field-req">*</span>
                </label>
                <textarea
                  name="rationale"
                  class={["g-textarea", if(field_error(@step_errors, "rationale"), do: "error")]}
                  rows="4"
                  placeholder="Because it provides a consistent, policy-aware data layer…"
                  phx-debounce="500"
                >{@params["rationale"]}</textarea>
                <div :if={field_error(@step_errors, "rationale")} class="g-field-error">
                  {field_error(@step_errors, "rationale")}
                </div>
              </div>

              <div class="g-field">
                <label class="g-field-label">Alternatives considered</label>
                <textarea
                  name="alternatives_considered"
                  class="g-textarea"
                  rows="3"
                  placeholder="Plain Ecto, raw SQL…"
                  phx-debounce="500"
                >{@params["alternatives_considered"]}</textarea>
              </div>
            </div>
          </div>

          <%!-- Step 3: Consequences --%>
          <div :if={@step == 3} class="g-form-card">
            <div class="g-form-card-header">
              <div class="g-form-card-title">Consequences</div>
              <div class="g-form-card-sub">
                Document the trade-offs — both positive and negative.
              </div>
            </div>
            <div class="g-form-card-body">
              <div class="g-field">
                <label class="g-field-label">Positive consequences</label>
                <textarea
                  name="positive_consequences"
                  class="g-textarea"
                  rows="4"
                  placeholder="Consistent policy enforcement, reduced boilerplate…"
                  phx-debounce="500"
                >{@params["positive_consequences"]}</textarea>
              </div>

              <div class="g-field">
                <label class="g-field-label">Negative consequences</label>
                <textarea
                  name="negative_consequences"
                  class="g-textarea"
                  rows="4"
                  placeholder="Learning curve, slower initial setup…"
                  phx-debounce="500"
                >{@params["negative_consequences"]}</textarea>
              </div>
            </div>
          </div>

          <%!-- Step 4: Review --%>
          <div :if={@step == 4} class="g-form-card">
            <div class="g-form-card-header">
              <div class="g-form-card-title">Review & submit</div>
              <div class="g-form-card-sub">
                Check your decision before saving.
              </div>
            </div>
            <div class="g-form-card-body">
              <div class="g-info-box">
                Review the preview on the right. Go back to any step to make changes.
                When satisfied, click <strong>Submit</strong>.
              </div>
            </div>
          </div>
        </div>

        <div class="g-preview-col">
          <.g_adr_preview params={@params} />
        </div>
      </div>

      <div class="g-footer-bar">
        <div class="g-footer-left">
          <span style="font-size:12px;color:var(--g-text-tertiary)">
            Step {@step} of {@steps}
          </span>
        </div>
        <div class="g-footer-right">
          <button :if={@step > 1} type="button" phx-click="back" class="g-btn g-btn-ghost">
            Back
          </button>
          <.link navigate={~p"/decisions"} class="g-btn g-btn-ghost">
            Cancel
          </.link>
          <button type="submit" class="g-btn g-btn-primary">
            {if @step < @steps, do: "Continue", else: "Submit"}
          </button>
        </div>
      </div>
    </form>
    """
  end
end
