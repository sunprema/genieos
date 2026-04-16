defmodule Genieos.MCP do
  use Ash.Domain, otp_app: :genieos

  resources do
    resource Genieos.MCP.ApprovalRequest do
      define :create_approval_request, action: :create
      define :list_approval_requests, action: :read
      define :get_approval_request, action: :read, get_by: [:id]
      define :approve_request, action: :approve
      define :reject_request, action: :reject
      define :expire_request, action: :expire
    end
  end

  @doc """
  Returns the count of currently pending approval requests.
  """
  def count_pending_approvals do
    require Ash.Query

    Genieos.MCP.ApprovalRequest
    |> Ash.Query.filter(status == :pending)
    |> Ash.count!(authorize?: false)
  end

  @doc """
  Returns up to `limit` pending approval requests, oldest first.
  """
  def list_pending_approvals(limit \\ 3) do
    require Ash.Query

    Genieos.MCP.ApprovalRequest
    |> Ash.Query.filter(status == :pending)
    |> Ash.Query.sort(inserted_at: :asc)
    |> Ash.Query.limit(limit)
    |> Ash.read!(authorize?: false)
  end
end
