defmodule GenieosWeb.ApprovalsLive do
  use GenieosWeb, :live_view

  alias Genieos.MCP
  alias Genieos.Skills
  alias Genieos.Decisions

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Genieos.PubSub, "approvals:new")
    end

    socket =
      socket
      |> assign(:current_scope, %{page: :approvals})
      |> assign(:pending, load_pending())

    {:ok, socket}
  end

  @impl true
  def handle_params(_params, _uri, socket), do: {:noreply, socket}

  @impl true
  def handle_event("approve", %{"id" => id}, socket) do
    case MCP.get_approval_request(id, authorize?: false) do
      {:ok, req} ->
        case MCP.approve_request(req, authorize?: false) do
          {:ok, _} ->
            {:noreply,
             socket
             |> put_flash(:info, "Approval granted.")
             |> assign(:pending, load_pending())}

          {:error, reason} ->
            {:noreply, put_flash(socket, :error, "Could not approve: #{inspect(reason)}")}
        end

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Request not found.")}
    end
  end

  def handle_event("reject", %{"id" => id}, socket) do
    case MCP.get_approval_request(id, authorize?: false) do
      {:ok, req} ->
        case MCP.reject_request(req, authorize?: false) do
          {:ok, _} ->
            {:noreply,
             socket
             |> put_flash(:info, "Request rejected.")
             |> assign(:pending, load_pending())}

          {:error, reason} ->
            {:noreply, put_flash(socket, :error, "Could not reject: #{inspect(reason)}")}
        end

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Request not found.")}
    end
  end

  @impl true
  def handle_info(_msg, socket) do
    {:noreply, assign(socket, :pending, load_pending())}
  end

  # --- private helpers ---

  defp load_pending do
    require Ash.Query

    Genieos.MCP.ApprovalRequest
    |> Ash.Query.filter(status == :pending)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.read!(authorize?: false)
  end

  defp skill_name(skill_id) do
    case Skills.get_skill(skill_id, authorize?: false) do
      {:ok, skill} -> skill.name
      _ -> String.slice(skill_id, 0, 12)
    end
  end

  defp adr_title(adr_id) do
    case Decisions.get_adr(adr_id, authorize?: false) do
      {:ok, adr} -> adr.title
      _ -> String.slice(adr_id, 0, 12)
    end
  end

  defp format_expires_at(dt) do
    diff = DateTime.diff(dt, DateTime.utc_now(), :second)

    cond do
      diff <= 0 -> "expired"
      diff < 60 -> "#{diff}s"
      diff < 3600 -> "#{div(diff, 60)}m"
      true -> "#{div(diff, 3600)}h"
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="g-page-header">
      <div>
        <div class="g-page-title">Pending Approvals</div>
        <div class="g-page-sub">Agent skill executions awaiting human authorization</div>
      </div>
    </div>

    <div :if={@pending == []} class="g-empty-state" style="padding:60px;text-align:center">
      <div style="font-size:32px;margin-bottom:12px">✓</div>
      <div style="font-size:14px;color:var(--g-text-primary);font-weight:500">
        No pending approvals
      </div>
      <div style="font-size:12px;color:var(--g-text-tertiary);margin-top:4px">
        Approval requests appear here when agents invoke skills with approval governance rules.
      </div>
    </div>

    <div :if={@pending != []} class="g-approvals-list">
      <div :for={req <- @pending} class="g-approval-card">
        <div class="g-approval-card-header">
          <div class="g-approval-card-title">
            Skill: <span class="g-mono">{skill_name(req.skill_id)}</span>
          </div>
          <div class="g-approval-timer" title={"Expires at #{req.expires_at}"}>
            ⏱ {format_expires_at(req.expires_at)}
          </div>
        </div>

        <div class="g-approval-card-meta">
          <div class="g-review-row">
            <span class="g-review-label">Agent</span>
            <span class="g-mono">{req.agent_id}</span>
          </div>
          <div class="g-review-row">
            <span class="g-review-label">Governing ADR</span>
            <span>{adr_title(req.adr_id)}</span>
          </div>
          <div class="g-review-row">
            <span class="g-review-label">Approver roles</span>
            <span>{Enum.join(req.approver_roles, ", ")}</span>
          </div>
          <div :if={req.context != %{}} class="g-review-row">
            <span class="g-review-label">Context</span>
            <span class="g-mono" style="font-size:11px">{Jason.encode!(req.context)}</span>
          </div>
        </div>

        <div :if={req.arguments != %{}} class="g-detail-section" style="margin:8px 0 0">
          <div class="g-detail-section-label">Arguments</div>
          <pre class="g-code-block" style="margin-top:4px;font-size:10px">{Jason.encode!(req.arguments, pretty: true)}</pre>
        </div>

        <div class="g-approval-card-actions">
          <button
            type="button"
            class="g-btn g-btn-success"
            phx-click="approve"
            phx-value-id={req.id}
            data-confirm="Approve this skill execution?"
          >
            Approve
          </button>
          <button
            type="button"
            class="g-btn g-btn-danger"
            phx-click="reject"
            phx-value-id={req.id}
            data-confirm="Reject this approval request?"
          >
            Reject
          </button>
        </div>
      </div>
    </div>
    """
  end
end
