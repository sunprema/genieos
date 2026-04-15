defmodule Genieos.Accounts do
  use Ash.Domain, otp_app: :genieos, extensions: [AshAdmin.Domain]

  admin do
    show? true
  end

  resources do
    resource Genieos.Accounts.Token
    resource Genieos.Accounts.User
  end
end
