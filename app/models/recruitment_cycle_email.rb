# frozen_string_literal: true

# One row for each automated recruitment cycle email to a user. The row is
# saved before the email is sent, and the unique index stops a user getting
# the same email twice for a cycle. A row with no sent_at is a send that did
# not finish: Notify may or may not have sent it.
class RecruitmentCycleEmail < ApplicationRecord
  belongs_to :user
  belongs_to :recruitment_cycle

  enum :kind, {
    rollover: "rollover",
    publish_reminder: "publish_reminder",
    cycle_open: "cycle_open",
  }, validate: true
end
