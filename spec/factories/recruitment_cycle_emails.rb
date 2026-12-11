# frozen_string_literal: true

FactoryBot.define do
  factory :recruitment_cycle_email do
    user
    recruitment_cycle { find_or_create :recruitment_cycle }
    kind { "rollover" }
    sent_at { Time.current }
  end
end
