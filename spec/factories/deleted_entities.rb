# frozen_string_literal: true

FactoryBot.define do
  factory :deleted_entity do
    entity_name { "candidate" }
    sequence(:entity_id)
    deleted_records { { "candidate" => [entity_id], "saved_course" => [456, 457] } }
  end
end
