defmodule Genieos.Agents do
  use Ash.Domain, otp_app: :genieos

  resources do
    resource Genieos.Agents.Agent do
      define :create_agent, action: :create
      define :update_agent, action: :update
      define :list_agents, action: :read
      define :get_agent, action: :read, get_by: [:id]
      define :get_agent_by_external_id, action: :read, get_by: [:external_id]
      define :touch_agent, action: :touch
      define :block_agent, action: :block, args: [:block_reason]
      define :unblock_agent, action: :unblock
    end
  end
end
