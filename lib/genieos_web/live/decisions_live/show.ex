defmodule GenieosWeb.DecisionsLive.Show do
  use GenieosWeb, :live_view

  import GenieosWeb.Components.ImpactGraph

  alias Genieos.Decisions

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "adrs:changed")
    end

    {:ok, assign(socket, :current_scope, %{page: :decisions})}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    case Decisions.get_adr(id, authorize?: false) do
      {:ok, adr} ->
        {:ok, impact_edges} = Genieos.Graph.ImpactQuery.run(adr.id)
        {:noreply, assign(socket, adr: adr, impact_edges: impact_edges)}

      {:error, _} ->
        {:noreply,
         socket
         |> put_flash(:error, "Decision not found.")
         |> push_navigate(to: ~p"/decisions")}
    end
  end

  @impl true
  def handle_event("accept", _params, socket) do
    case Decisions.accept_adr(socket.assigns.adr, authorize?: false) do
      {:ok, adr} ->
        {:noreply, assign(socket, adr: adr)}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not accept: #{inspect(reason)}")}
    end
  end

  def handle_event("destroy", _params, socket) do
    case Decisions.destroy_adr(socket.assigns.adr, authorize?: false) do
      {:ok, _} ->
        {:noreply,
         socket
         |> put_flash(:info, "Decision deprecated.")
         |> push_navigate(to: ~p"/decisions")}

      {:error, reason} ->
        {:noreply, put_flash(socket, :error, "Could not deprecate: #{inspect(reason)}")}
    end
  end

  @impl true
  def handle_info({:adr_accepted, %{id: id}}, socket) do
    if socket.assigns.adr.id == id do
      {:ok, adr} = Decisions.get_adr(id, authorize?: false)
      {:ok, impact_edges} = Genieos.Graph.ImpactQuery.run(id)
      {:noreply, assign(socket, adr: adr, impact_edges: impact_edges)}
    else
      {:noreply, socket}
    end
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  defp adr_short_id(adr) do
    "ADR-#{String.slice(adr.id, 0, 4) |> String.upcase()}"
  end

  defp status_label(:proposed), do: "Proposed"
  defp status_label(:accepted), do: "Accepted"
  defp status_label(:deprecated), do: "Deprecated"
  defp status_label(:superseded), do: "Superseded"
  defp status_label(s), do: to_string(s)

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-body">
      <div class="g-breadcrumb">
        <.link navigate={~p"/decisions"} class="g-crumb">Decisions</.link>
        <span class="g-sep">›</span>
        <span class="g-crumb g-crumb-current">{adr_short_id(@adr)}</span>
      </div>

      <div :if={@adr.locked} class="g-locked-banner">
        <svg viewBox="0 0 16 16" fill="none" style="width:13px;height:13px;flex-shrink:0">
          <rect x="3" y="7" width="10" height="7" rx="1.5" stroke="currentColor" stroke-width="1.2" />
          <path
            d="M5 7V5a3 3 0 0 1 6 0v2"
            stroke="currentColor"
            stroke-width="1.2"
            stroke-linecap="round"
          />
        </svg>
        This decision is locked. It cannot be edited until unlocked.
      </div>

      <div class="g-detail-header">
        <div>
          <div class="g-detail-id">{adr_short_id(@adr)}</div>
          <div class="g-detail-title">{@adr.title}</div>
          <div class="g-detail-meta">
            <span :if={@adr.module} class="g-detail-module">{@adr.module}</span>
            <span :if={@adr.author}>by {@adr.author}</span>
          </div>
          <div :if={@adr.tags != []} class="g-detail-tags">
            <span :for={tag <- @adr.tags} class="g-tag-pill">{tag}</span>
          </div>
        </div>
        <div class="g-detail-actions">
          <span class={"g-badge g-badge-#{@adr.status}"}>{status_label(@adr.status)}</span>
          <button
            :if={@adr.status == :proposed}
            phx-click="accept"
            class="g-btn g-btn-success"
            data-confirm="Accept this decision?"
          >
            Accept
          </button>
          <.link
            :if={not @adr.locked}
            navigate={~p"/decisions/#{@adr.id}/edit"}
            class="g-btn g-btn-secondary"
          >
            Edit
          </.link>
          <button
            :if={@adr.status not in [:deprecated, :superseded]}
            phx-click="destroy"
            class="g-btn g-btn-danger"
            data-confirm="Deprecate this decision?"
          >
            Deprecate
          </button>
        </div>
      </div>

      <div class="g-detail-body">
        <div class="g-detail-section">
          <div class="g-detail-section-label">Decision</div>
          <div class="g-detail-section-body">{@adr.decision_statement}</div>
        </div>

        <div class="g-detail-section">
          <div class="g-detail-section-label">Rationale</div>
          <div class="g-detail-section-body">{@adr.rationale}</div>
        </div>

        <div
          :if={@adr.alternatives_considered && @adr.alternatives_considered != ""}
          class="g-detail-section"
        >
          <div class="g-detail-section-label">Alternatives considered</div>
          <div class="g-detail-section-body">{@adr.alternatives_considered}</div>
        </div>

        <div
          :if={@adr.positive_consequences && @adr.positive_consequences != ""}
          class="g-detail-section"
        >
          <div class="g-detail-section-label">Positive consequences</div>
          <div class="g-detail-section-body">{@adr.positive_consequences}</div>
        </div>

        <div
          :if={@adr.negative_consequences && @adr.negative_consequences != ""}
          class="g-detail-section"
        >
          <div class="g-detail-section-label">Negative consequences</div>
          <div class="g-detail-section-body">{@adr.negative_consequences}</div>
        </div>

        <div :if={@adr.links != []} class="g-detail-section">
          <div class="g-detail-section-label">Links</div>
          <ul class="g-detail-links">
            <li :for={link <- @adr.links}>{link}</li>
          </ul>
        </div>
      </div>

      <div class="g-detail-section g-governed-skills-section">
        <div class="g-detail-section-label">Governed skills</div>
        <.impact_graph adr={@adr} edges={@impact_edges} />
      </div>
    </div>
    """
  end
end
