defmodule Genieos.Decisions do
  use Ash.Domain, otp_app: :genieos

  resources do
    resource Genieos.Decisions.ADR do
      define :create_adr, action: :create
      define :update_adr, action: :update
      define :list_adrs, action: :read
      define :get_adr, action: :read, get_by: [:id]
      define :accept_adr, action: :accept
      define :supersede_adr, action: :supersede, args: [:superseded_by]
      define :destroy_adr, action: :destroy
      define :update_adr_embedding, action: :update_embedding
    end
  end
end
