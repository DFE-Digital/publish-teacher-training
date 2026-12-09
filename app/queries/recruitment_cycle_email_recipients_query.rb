# frozen_string_literal: true

# Users who get the automated emails for a recruitment cycle: active users,
# not admins, with permission on at least one kept provider in the cycle.
class RecruitmentCycleEmailRecipientsQuery
  def initialize(recruitment_cycle:)
    @recruitment_cycle = recruitment_cycle
  end

  def call
    User.active.non_admins.where(id: UserPermission.where(provider_id: @recruitment_cycle.providers.select(:id)).select(:user_id))
  end
end
