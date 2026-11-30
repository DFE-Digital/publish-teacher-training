class Session < ApplicationRecord
  audited only: %i[sessionable_type sessionable_id]
  INACTIVITY_TIMEOUT = 30.minutes

  belongs_to :sessionable, polymorphic: true

  validates :session_key, presence: true

  def active?
    updated_at > INACTIVITY_TIMEOUT.ago
  end
end
