defmodule Genieos.Skills do
  use Ash.Domain, otp_app: :genieos

  resources do
    resource Genieos.Skills.Skill do
      define :create_skill, action: :create
      define :update_skill, action: :update
      define :list_skills, action: :read
      define :get_skill, action: :read, get_by: [:id]
      define :certify_skill, action: :certify
      define :reject_skill, action: :reject, args: [:rejection_reason]
      define :submit_skill_for_review, action: :submit_for_review
      define :increment_execution, action: :increment_execution, args: [:success]
      define :update_skill_embedding, action: :update_embedding
    end
  end
end
