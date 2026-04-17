defmodule GenieosWeb.DecisionsLive.Edit do
  use GenieosWeb, :live_view

  alias Genieos.Decisions

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :current_scope, %{page: :decisions})}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    case Decisions.get_adr(id, authorize?: false) do
      {:ok, adr} ->
        if adr.locked do
          {:noreply,
           socket
           |> put_flash(:error, "This decision is locked and cannot be edited.")
           |> push_navigate(to: ~p"/decisions/#{id}")}
        else
          params = %{
            "title" => adr.title || "",
            "status" => to_string(adr.status),
            "module" => adr.module || "",
            "author" => adr.author || "",
            "tags" => adr.tags || [],
            "locked" => adr.locked || false,
            "decision_statement" => adr.decision_statement || "",
            "rationale" => adr.rationale || "",
            "alternatives_considered" => adr.alternatives_considered || "",
            "positive_consequences" => adr.positive_consequences || "",
            "negative_consequences" => adr.negative_consequences || ""
          }

          {:noreply,
           socket
           |> assign(:adr, adr)
           |> assign(:params, params)
           |> assign(:errors, [])}
        end

      {:error, _} ->
        {:noreply,
         socket
         |> put_flash(:error, "Decision not found.")
         |> push_navigate(to: ~p"/decisions")}
    end
  end

  @impl true
  def handle_event("validate", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))
    {:noreply, assign(socket, :params, params)}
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

  def handle_event("save", form_params, socket) do
    params = Map.merge(socket.assigns.params, flatten_params(form_params))

    case validate_all(params) do
      :ok ->
        attrs = %{
          title: params["title"],
          module: params["module"],
          tags: params["tags"] || [],
          decision_statement: params["decision_statement"],
          rationale: params["rationale"],
          alternatives_considered: params["alternatives_considered"],
          positive_consequences: params["positive_consequences"],
          negative_consequences: params["negative_consequences"]
        }

        case Decisions.update_adr(socket.assigns.adr, attrs, authorize?: false) do
          {:ok, adr} ->
            {:noreply,
             socket
             |> put_flash(:info, "Decision updated.")
             |> push_navigate(to: ~p"/decisions/#{adr.id}")}

          {:error, reason} ->
            {:noreply, put_flash(socket, :error, "Could not update: #{inspect(reason)}")}
        end

      {:error, errors} ->
        {:noreply, assign(socket, params: params, errors: errors)}
    end
  end

  @impl true
  def handle_info(_msg, socket), do: {:noreply, socket}

  # --- private helpers ---

  defp flatten_params(params) do
    Map.drop(params, ["_target", "_csrf_token"])
  end

  defp validate_all(params) do
    errors =
      []
      |> add_error(params["title"] == "", "title", "Title is required")
      |> add_error(params["author"] == "", "author", "Author is required")
      |> add_error(
        params["decision_statement"] == "",
        "decision_statement",
        "Decision statement is required"
      )
      |> add_error(params["rationale"] == "", "rationale", "Rationale is required")

    if errors == [], do: :ok, else: {:error, errors}
  end

  defp add_error(errors, true, field, message), do: errors ++ [{field, message}]
  defp add_error(errors, false, _field, _message), do: errors

  defp field_error(errors, field) do
    case Enum.find(errors, fn {f, _} -> f == field end) do
      {_, msg} -> msg
      nil -> nil
    end
  end

  defp adr_short_id(adr) do
    "ADR-#{String.slice(adr.id, 0, 4) |> String.upcase()}"
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-topbar">
      <span class="g-topbar-title">Decisions</span>
    </div>
    <div class="g-body">
      <div class="g-breadcrumb">
        <.link navigate={~p"/decisions"} class="g-crumb">Decisions</.link>
        <span class="g-sep">›</span>
        <.link navigate={~p"/decisions/#{@adr.id}"} class="g-crumb">{adr_short_id(@adr)}</.link>
        <span class="g-sep">›</span>
        <span class="g-crumb g-crumb-current">Edit</span>
      </div>

      <div class="g-page-title" style="margin-bottom:20px">Edit decision</div>

      <form phx-submit="save" phx-change="validate">
        <div class="g-form-body">
          <div class="g-form-col">
            <div class="g-form-card">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Basic information</div>
              </div>
              <div class="g-form-card-body">
                <div class="g-field">
                  <label class="g-field-label">
                    Title <span class="g-field-req">*</span>
                  </label>
                  <input
                    type="text"
                    name="title"
                    class={["g-input", if(field_error(@errors, "title"), do: "error")]}
                    value={@params["title"]}
                    phx-debounce="300"
                  />
                  <div :if={field_error(@errors, "title")} class="g-field-error">
                    {field_error(@errors, "title")}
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
                      class={["g-input", if(field_error(@errors, "author"), do: "error")]}
                      value={@params["author"]}
                      phx-debounce="300"
                    />
                    <div :if={field_error(@errors, "author")} class="g-field-error">
                      {field_error(@errors, "author")}
                    </div>
                  </div>
                </div>

                <div class="g-field">
                  <label class="g-field-label">Tags</label>
                  <.g_tag_input tags={@params["tags"]} />
                </div>

                <div class="g-field">
                  <label class="g-field-label">
                    Lock decision
                    <span class="g-field-hint">
                      Locked decisions cannot be edited until unlocked.
                    </span>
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

            <div class="g-form-card" style="margin-top:16px">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Decision & rationale</div>
              </div>
              <div class="g-form-card-body">
                <div class="g-field">
                  <label class="g-field-label">
                    Decision statement <span class="g-field-req">*</span>
                  </label>
                  <textarea
                    name="decision_statement"
                    class={["g-textarea", if(field_error(@errors, "decision_statement"), do: "error")]}
                    rows="4"
                    phx-debounce="500"
                  >{@params["decision_statement"]}</textarea>
                  <div :if={field_error(@errors, "decision_statement")} class="g-field-error">
                    {field_error(@errors, "decision_statement")}
                  </div>
                </div>

                <div class="g-field">
                  <label class="g-field-label">
                    Rationale <span class="g-field-req">*</span>
                  </label>
                  <textarea
                    name="rationale"
                    class={["g-textarea", if(field_error(@errors, "rationale"), do: "error")]}
                    rows="4"
                    phx-debounce="500"
                  >{@params["rationale"]}</textarea>
                  <div :if={field_error(@errors, "rationale")} class="g-field-error">
                    {field_error(@errors, "rationale")}
                  </div>
                </div>

                <div class="g-field">
                  <label class="g-field-label">Alternatives considered</label>
                  <textarea
                    name="alternatives_considered"
                    class="g-textarea"
                    rows="3"
                    phx-debounce="500"
                  >{@params["alternatives_considered"]}</textarea>
                </div>
              </div>
            </div>

            <div class="g-form-card" style="margin-top:16px">
              <div class="g-form-card-header">
                <div class="g-form-card-title">Consequences</div>
              </div>
              <div class="g-form-card-body">
                <div class="g-field">
                  <label class="g-field-label">Positive consequences</label>
                  <textarea
                    name="positive_consequences"
                    class="g-textarea"
                    rows="3"
                    phx-debounce="500"
                  >{@params["positive_consequences"]}</textarea>
                </div>

                <div class="g-field">
                  <label class="g-field-label">Negative consequences</label>
                  <textarea
                    name="negative_consequences"
                    class="g-textarea"
                    rows="3"
                    phx-debounce="500"
                  >{@params["negative_consequences"]}</textarea>
                </div>
              </div>
            </div>
          </div>

          <div class="g-preview-col">
            <.g_adr_preview params={@params} />
          </div>
        </div>

        <div class="g-footer-bar">
          <div class="g-footer-left"></div>
          <div class="g-footer-right">
            <.link navigate={~p"/decisions/#{@adr.id}"} class="g-btn g-btn-ghost">
              Cancel
            </.link>
            <button type="submit" class="g-btn g-btn-primary">Save changes</button>
          </div>
        </div>
      </form>
    </div>
    """
  end
end
