defmodule GenieosWeb.SkillsLive.EdgeRow do
  use GenieosWeb, :live_component

  alias Genieos.Graph

  @impl true
  def update(assigns, socket) do
    {:ok, assign(socket, assigns)}
  end

  @impl true
  def handle_event("toggle_enforcement", _params, socket) do
    edge = socket.assigns.edge
    new_active = !edge.enforcement_active

    case Graph.get_edge(edge.id, authorize?: false) do
      {:ok, ash_edge} ->
        case Graph.update_edge(ash_edge, %{enforcement_active: new_active}, authorize?: false) do
          {:ok, _} ->
            send(self(), :reload_edges)

          {:error, reason} ->
            send(
              self(),
              {:edge_error, "Could not update enforcement: #{inspect(reason)}"}
            )
        end

      {:error, _} ->
        send(self(), {:edge_error, "Edge not found"})
    end

    {:noreply, socket}
  end

  def handle_event("delete_edge", _params, socket) do
    edge = socket.assigns.edge

    case Graph.get_edge(edge.id, authorize?: false) do
      {:ok, ash_edge} ->
        case Graph.destroy_edge(ash_edge, authorize?: false) do
          :ok ->
            send(self(), :reload_edges)

          {:ok, _} ->
            send(self(), :reload_edges)

          {:error, reason} ->
            send(self(), {:edge_error, "Could not delete: #{inspect(reason)}"})
        end

      {:error, _} ->
        send(self(), {:edge_error, "Edge not found"})
    end

    {:noreply, socket}
  end

  defp edge_type_label(:precondition), do: "Precondition"
  defp edge_type_label(:constraint), do: "Constraint"
  defp edge_type_label(:audit), do: "Audit"
  defp edge_type_label(:approval), do: "Approval"
  defp edge_type_label(t), do: to_string(t)

  defp meta_summary(:precondition, meta) do
    arg = meta["argument_name"] || meta[:argument_name]
    if arg, do: "Requires: #{arg}", else: "No argument configured"
  end

  defp meta_summary(:constraint, meta) do
    mod = meta["assertion_module"] || meta[:assertion_module]
    fn_ = meta["assertion_fn"] || meta[:assertion_fn]
    if mod, do: "Assert: #{mod}.#{fn_}", else: "No assertion configured"
  end

  defp meta_summary(:audit, meta) do
    fields = meta["fields"] || meta[:fields] || []
    "Log: #{Enum.join(fields, ", ")}"
  end

  defp meta_summary(:approval, meta) do
    ctx = meta["trigger_context"] || meta[:trigger_context]
    if ctx, do: "Trigger: #{ctx}", else: "No trigger configured"
  end

  defp meta_summary(_, _), do: ""

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-edge-row">
      <div class="g-edge-row-source">
        <span class="g-edge-adr-id">
          {if @adr, do: "ADR-#{String.slice(@adr.id, 0, 4) |> String.upcase()}", else: "ADR-????"}
        </span>
        <span class="g-edge-adr-title">
          {if @adr, do: @adr.title, else: @edge.source_id}
        </span>
      </div>

      <div class="g-edge-row-type">
        <span class={"g-edge-type-badge g-edge-type-#{@edge.edge_type}"}>
          {edge_type_label(@edge.edge_type)}
        </span>
      </div>

      <div class="g-edge-row-meta">
        {meta_summary(@edge.edge_type, @edge.metadata)}
      </div>

      <div class="g-edge-row-actions">
        <div
          class="g-toggle-wrap"
          title={
            if @adr && @adr.status != :accepted,
              do:
                "Accept ADR-#{String.slice(@adr.id, 0, 4) |> String.upcase()} to activate enforcement",
              else: nil
          }
        >
          <button
            type="button"
            class={["g-toggle", if(@edge.enforcement_active, do: "on")]}
            phx-click="toggle_enforcement"
            phx-target={@myself}
            disabled={@adr && @adr.status != :accepted}
          >
            <div class="g-toggle-slider"></div>
          </button>
        </div>

        <button
          type="button"
          class="g-icon-btn g-icon-btn-danger"
          phx-click="delete_edge"
          phx-target={@myself}
          title="Remove governance rule"
          data-confirm="Remove this governance rule?"
        >
          <svg viewBox="0 0 16 16" fill="none" style="width:13px;height:13px">
            <path
              d="M3 4h10M6 4V2h4v2M5 4v8a1 1 0 0 0 1 1h4a1 1 0 0 0 1-1V4"
              stroke="currentColor"
              stroke-width="1.2"
              stroke-linecap="round"
              stroke-linejoin="round"
            />
          </svg>
        </button>
      </div>
    </div>
    """
  end
end
