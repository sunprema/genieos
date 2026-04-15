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
end
