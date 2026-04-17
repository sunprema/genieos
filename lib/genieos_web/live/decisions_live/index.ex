defmodule GenieosWeb.DecisionsLive.Index do
  use GenieosWeb, :live_view

  alias Genieos.Decisions

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "adrs:changed")
    end

    adrs = Decisions.list_adrs!(authorize?: false)

    socket =
      socket
      |> assign(:current_scope, %{page: :decisions})
      |> assign(:all_adrs, adrs)
      |> assign(:filtered_adrs, adrs)
      |> assign(:active_filter, "all")
      |> assign(:search_query, "")

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("filter", %{"status" => status}, socket) do
    filtered = filter_by_status(socket.assigns.all_adrs, status)
    {:noreply, assign(socket, filtered_adrs: filtered, active_filter: status)}
  end

  def handle_event("search", %{"q" => q}, socket) do
    query = String.downcase(String.trim(q))
    filtered = filter_by_search(socket.assigns.all_adrs, query)
    filtered = filter_by_status(filtered, socket.assigns.active_filter)
    {:noreply, assign(socket, filtered_adrs: filtered, search_query: q)}
  end

  @impl true
  def handle_info({:adr_accepted, _adr}, socket), do: reload_adrs(socket)
  def handle_info({:adr_created, _adr}, socket), do: reload_adrs(socket)
  def handle_info({:adr_updated, _adr}, socket), do: reload_adrs(socket)
  def handle_info(_msg, socket), do: {:noreply, socket}

  defp reload_adrs(socket) do
    adrs = Decisions.list_adrs!(authorize?: false)
    filtered = filter_by_status(adrs, socket.assigns.active_filter)
    {:noreply, assign(socket, all_adrs: adrs, filtered_adrs: filtered)}
  end

  defp filter_by_status(adrs, "all"), do: adrs

  defp filter_by_status(adrs, status) do
    Enum.filter(adrs, &(to_string(&1.status) == status))
  end

  defp filter_by_search(adrs, ""), do: adrs

  defp filter_by_search(adrs, query) do
    Enum.filter(adrs, fn adr ->
      String.contains?(String.downcase(adr.title), query) ||
        (adr.module && String.contains?(String.downcase(adr.module), query))
    end)
  end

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
    <div class="g-topbar">
      <span class="g-topbar-title">Decisions</span>

      <div style="display:flex;gap:8px;">
        <.link navigate={~p"/decisions/new"} class="g-btn g-btn-primary">
          + New Decision
        </.link>
      </div>
    </div>
    <div class="g-body">
      <div class="g-toolbar">
        <div class="g-filter-pills">
          <button
            class={["g-filter-pill", if(@active_filter == "all", do: "active")]}
            phx-click="filter"
            phx-value-status="all"
          >
            All <span class="g-filter-count">{length(@all_adrs)}</span>
          </button>
          <button
            class={["g-filter-pill", if(@active_filter == "accepted", do: "active")]}
            phx-click="filter"
            phx-value-status="accepted"
          >
            Accepted
            <span class="g-filter-count">
              {Enum.count(@all_adrs, &(&1.status == :accepted))}
            </span>
          </button>
          <button
            class={["g-filter-pill", if(@active_filter == "proposed", do: "active")]}
            phx-click="filter"
            phx-value-status="proposed"
          >
            Proposed
            <span class="g-filter-count">
              {Enum.count(@all_adrs, &(&1.status == :proposed))}
            </span>
          </button>
          <button
            class={["g-filter-pill", if(@active_filter == "deprecated", do: "active")]}
            phx-click="filter"
            phx-value-status="deprecated"
          >
            Deprecated
            <span class="g-filter-count">
              {Enum.count(@all_adrs, &(&1.status == :deprecated))}
            </span>
          </button>
        </div>

        <input
          type="text"
          class="g-search-input"
          placeholder="Search decisions…"
          value={@search_query}
          phx-keyup="search"
          phx-value-q=""
          phx-debounce="200"
          name="q"
        />
      </div>

      <div class="g-decision-list">
        <div :if={@filtered_adrs == []} class="g-empty-state">
          No decisions match the current filter.
        </div>
        <div :for={adr <- @filtered_adrs} class="g-decision-row">
          <div class="g-decision-id">{adr_short_id(adr)}</div>
          <div class="g-decision-main">
            <.link navigate={~p"/decisions/#{adr.id}"} class="g-decision-title">
              {adr.title}
            </.link>
            <div class="g-decision-meta">
              <span :if={adr.module} class="g-decision-module">{adr.module}</span>
              <span :if={adr.author} class="g-decision-author">{adr.author}</span>
              <span :if={adr.tags != []} class="g-decision-tags">
                <span :for={tag <- Enum.take(adr.tags, 3)} class="g-tag-pill g-tag-pill-sm">
                  {tag}
                </span>
              </span>
            </div>
          </div>
          <div class="g-decision-right">
            <span class={"g-badge g-badge-#{adr.status}"}>{status_label(adr.status)}</span>
            <span :if={adr.locked} class="g-locked-icon" title="Locked">
              <svg viewBox="0 0 16 16" fill="none" style="width:12px;height:12px">
                <rect
                  x="3"
                  y="7"
                  width="10"
                  height="7"
                  rx="1.5"
                  stroke="currentColor"
                  stroke-width="1.2"
                />
                <path
                  d="M5 7V5a3 3 0 0 1 6 0v2"
                  stroke="currentColor"
                  stroke-width="1.2"
                  stroke-linecap="round"
                />
              </svg>
            </span>
          </div>
        </div>
      </div>
    </div>
    """
  end
end
