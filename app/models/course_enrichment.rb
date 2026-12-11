# frozen_string_literal: true

class CourseEnrichment < ApplicationRecord
  include TouchCourse
  include RecruitmentCycleHelper

  audited only: :status, associated_with: :course

  enum :status, { draft: 0, published: 1, rolled_over: 2, withdrawn: 3 }

  attribute :version, :integer, default: 2

  INTERVIEW_LOCATION_VALUES = ["online", "in person", "both", nil].freeze
  FEE_ATTRIBUTES = %i[fee_uk_eu fee_international fee_schedule additional_fees financial_support fee_details].freeze

  jsonb_accessor :json_data,
                 about_course: [:string, { store_key: "AboutCourse" }],
                 course_length: [:string, { store_key: "CourseLength" }],
                 fee_details: [:string, { store_key: "FeeDetails" }],
                 fee_international: [:integer, { store_key: "FeeInternational" }],
                 fee_uk_eu: [:integer, { store_key: "FeeUkEu" }],
                 financial_support: [:string, { store_key: "FinancialSupport" }],
                 how_school_placements_work: [:string,
                                              { store_key: "HowSchoolPlacementsWork" }],
                 interview_process: [:string, { store_key: "InterviewProcess" }],
                 other_requirements: [:string, { store_key: "OtherRequirements" }],
                 personal_qualities: [:string, { store_key: "PersonalQualities" }],
                 required_qualifications: [:string, { store_key: "Qualifications" }],
                 salary_details: [:string, { store_key: "SalaryDetails" }],
                 salary_fee_details: [:string, { store_key: "SalaryFeeDetails" }],
                 placement_selection_criteria: [:string, { store_key: "PlacementSelectionCriteria" }],
                 duration_per_school: [:string, { store_key: "DurationPerSchool" }],
                 theoretical_training_location: [:string, { store_key: "TheoreticalTrainingLocation" }],
                 theoretical_training_duration: [:string, { store_key: "TheoreticalTrainingDuration" }],
                 placement_school_activities: [:string, { store_key: "PlacementSchoolActivities" }],
                 support_and_mentorship: [:string, { store_key: "SupportAndMentorship" }],
                 theoretical_training_activities: [:string, { store_key: "TheoreticalTrainingActivities" }],
                 assessment_methods: [:string, { store_key: "AssessmentMethods" }],
                 interview_location: [:string, { store_key: "InterviewLocation" }],
                 fee_schedule: [:string, { store_key: "FeeSchedule" }],
                 additional_fees: [:string, { store_key: "AdditionalFees" }]

  delegate :train_with_disability, to: :provider, prefix: true, allow_nil: true
  delegate :train_with_disability=, to: :provider, prefix: true

  delegate :about_us, to: :provider, prefix: true, allow_nil: true
  delegate :about_us=, to: :provider, prefix: true

  delegate :value_proposition, to: :provider, prefix: true, allow_nil: true
  delegate :value_proposition=, to: :provider, prefix: true

  before_validation :apply_publish_changes, on: :publish
  before_update :bump_last_published_timestamp_on_live_edit, if: :bump_last_published_timestamp_on_live_edit?
  # Course holds the fees while reads move over from the enrichment; only the
  # latest enrichment, the one Publish edits, speaks for the course.
  after_save :sync_fees_to_course, if: -> { previously_new_record? || saved_change_to_json_data? }

  belongs_to :course
  has_one :provider, through: :course

  scope :most_recent, -> { order(created_at: :desc, id: :desc) }
  scope :draft, -> { where(status: "draft").or(rolled_over) }

  def draft?
    status.in? %w[draft rolled_over]
  end

  # Course length and fees
  validates :course_length, presence: true, on: :publish

  validates :fee_uk_eu, presence: true, on: :publish, if: :is_fee_based?

  validates :fee_international, presence: true, on: :publish, if: -> { is_fee_based? && course.can_sponsor_student_visa? }

  validates :fee_uk_eu,
            numericality: { allow_blank: true,
                            only_integer: true,
                            greater_than_or_equal_to: 0,
                            less_than_or_equal_to: 100_000 },
            if: :is_fee_based?

  validates :fee_international,
            numericality: { allow_blank: true,
                            only_integer: true,
                            greater_than_or_equal_to: 0,
                            less_than_or_equal_to: 100_000 },
            if: :is_fee_based?

  validates :financial_support,
            words_count: { maximum: 250 }, on: :publish,
            if: -> { is_fee_based? && version == 1 }

  validates :financial_support,
            words_count: { maximum: 50 }, on: :publish,
            if: -> { is_fee_based? && version == 2 }

  # Course length and salary
  validates :salary_details, presence: true, on: :publish, unless: ->(record) { record.is_fee_based? || (record.course && record.course.recruitment_cycle.after?(2026)) }
  validates :salary_details, words_count: { maximum: 250 }, unless: ->(record) { record.is_fee_based? || (record.course && record.course.recruitment_cycle.after?(2026)) }

  validates :salary_fee_details, words_count: { maximum: 100 }
  # Requirements and qualifications

  validates :required_qualifications, presence: true, on: :publish, if: :required_qualifications_needed?
  validates :required_qualifications, words_count: { maximum: 100 }

  validates :personal_qualities, words_count: { maximum: 100 }
  validates :other_requirements, words_count: { maximum: 100 }

  # v2 validations
  validates :placement_selection_criteria, presence: true, on: :publish, if: -> { version == 2 }
  validates :placement_selection_criteria, words_count: { maximum: 50 }
  validates :duration_per_school, presence: true, on: :publish, if: -> { version == 2 }
  validates :duration_per_school, words_count: { maximum: 50 }
  validates :theoretical_training_location, words_count: { maximum: 50 }

  validates :placement_school_activities, presence: true, on: :publish, if: -> { version == 2 }
  validates :placement_school_activities, words_count: { maximum: 150 }

  validates :support_and_mentorship, words_count: { maximum: 50 }

  validates :theoretical_training_activities, presence: true, on: :publish, if: -> { version == 2 }
  validates :theoretical_training_activities, words_count: { maximum: 150 }

  validates :interview_process, words_count: { maximum: 200, message: :too_long }, if: -> { version == 2 }, on: :publish

  # v2 optional fields
  validates :theoretical_training_duration, words_count: { maximum: 50 }
  validates :interview_location, inclusion: { in: INTERVIEW_LOCATION_VALUES }
  validates :fee_schedule, words_count: { maximum: 50 }, if: :is_fee_based?
  validates :additional_fees, words_count: { maximum: 50 }, if: :is_fee_based?
  validates :assessment_methods, words_count: { maximum: 50 }

  # V2 provider fields
  validates :provider_train_with_disability, presence: true, on: :publish, if: -> { version == 2 }
  validates :provider_train_with_disability, words_count: { maximum: 250 }, on: :publish

  validates :provider_about_us, presence: true, on: :publish, if: -> { version == 2 }
  validates :provider_about_us, words_count: { maximum: 100 }, on: :publish

  validates :provider_value_proposition, presence: true, on: :publish, if: -> { version == 2 }
  validates :provider_value_proposition, words_count: { maximum: 100 }, on: :publish

  def is_fee_based?
    course&.fee_based?
  end

  def has_been_published_before?
    last_published_timestamp_utc.present?
  end

  def apply_publish_changes
    self.version ||= 2
  end

  def publish(current_user)
    update(
      status: "published",
      last_published_timestamp_utc: Time.zone.now,
      updated_by_user_id: current_user.id,
    )
  end

  def unpublish(initial_draft: true)
    data = { status: :draft }
    data[:last_published_timestamp_utc] = nil if initial_draft
    update(data)
  end

  def withdraw
    update(status: "withdrawn")
  end

  def required_qualifications_needed?
    course&.provider&.recruitment_cycle&.year.to_i < Course::STRUCTURED_REQUIREMENTS_REQUIRED_FROM
  end

  def standard_course_length?
    course_length.in?(%w[OneYear TwoYears ThreeYears FourYears])
  end

private

  def bump_last_published_timestamp_on_live_edit?
    # Content lives in json_data; ignore association/metadata updates (e.g. course_id).
    published? && will_save_change_to_json_data?
  end

  def bump_last_published_timestamp_on_live_edit
    self.last_published_timestamp_utc = Time.zone.now
  end

  def sync_fees_to_course
    return unless course.enrichments.most_recent.pick(:id) == id

    course.update_columns(FEE_ATTRIBUTES.index_with { |attribute| public_send(attribute) })
  end
end
