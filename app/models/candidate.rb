class Candidate < ApplicationRecord
  audited
  validates :email_address, email_address: true

  normalizes :email_address, with: ->(value) { value&.strip&.downcase }, apply_to_nil: false

  has_many :sessions, as: :sessionable, inverse_of: :sessionable, dependent: :destroy
  has_many :authentications, as: :authenticable, inverse_of: :authenticable, dependent: :destroy

  has_many :saved_courses, dependent: :destroy
  has_many :saved_course_records, through: :saved_courses, source: :course
  has_many :recent_searches, class_name: "::RecentSearch", foreign_key: :find_candidate_id, inverse_of: :find_candidate, dependent: :destroy
  has_many :email_alerts, class_name: "Candidate::EmailAlert", dependent: :destroy

  INACTIVITY_PERIOD = 3.years
  INACTIVITY_GRACE_PERIOD = 4.weeks

  scope :due_inactivity_warning, lambda {
    cutoff = INACTIVITY_PERIOD.ago
    where(inactivity_email_sent_at: nil)
      .merge(where(last_signed_in_at: ..cutoff).or(where(last_signed_in_at: nil, created_at: ..cutoff)))
  }
  scope :due_inactivity_deletion, -> { where(inactivity_email_sent_at: ..INACTIVITY_GRACE_PERIOD.ago) }

  def self.lock_for_sign_in(id)
    lock("FOR NO KEY UPDATE").find_by(id:)
  end

  def saved_courses_without_withdrawn
    saved_courses.not_withdrawn
  end

  def self.search(query)
    return all if query.blank?

    pattern = "%#{ActiveRecord::Base.sanitize_sql_like(query)}%"
    where("email_address ILIKE ?", pattern)
  end

  def full_name
    email_address
  end
end
