# frozen_string_literal: true

# Unpleasant hack to stop autoload error on CI
require_relative "../services/providers/generate_course_code_service"

class Provider < ApplicationRecord
  include RegionCode
  include ChangedAt
  include Discard::Model
  include PgSearch::Model
  include VectorSearchable

  before_save :update_searchable, if: :accredited?
  before_create :set_defaults

  after_save :update_courses_program_type, if: :provider_type_previously_changed?
  after_update :retarget_user_notifications, if: :saved_change_to_provider_code?

  # Stored uppercase. Letters may be entered in either case; normalizes upcases them before validation.
  PROVIDER_CODE_FORMAT = /\A(?=[A-Z0-9]{3}\z)(?=.*\d)[A-Z0-9]{3}\z/

  has_associated_audits
  audited except: :changed_at

  enum :provider_type, {
    scitt: "B",
    lead_school: "Y",
    university: "O",
  }

  belongs_to :recruitment_cycle

  has_and_belongs_to_many :organisations, join_table: :organisation_provider

  has_many :users_via_organisation, through: :organisations, source: :users

  has_many :user_permissions
  has_many :users, through: :user_permissions

  has_many :sites, -> { where(site_type: :school).kept }, inverse_of: :provider
  has_many :study_sites, -> { where(site_type: :study_site).kept }, inverse_of: :provider, class_name: "Site"

  has_many :schools,
           class_name: "Provider::School",
           inverse_of: :provider,
           dependent: :delete_all
  has_many :gias_schools, through: :schools

  has_many :user_notifications,
           foreign_key: :provider_code,
           primary_key: :provider_code,
           inverse_of: :provider

  has_many :courses, -> { kept }, inverse_of: false
  has_one :ucas_preferences, class_name: "ProviderUCASPreference"
  has_many :contacts

  has_many :accredited_courses, # use current_accredited_courses to filter to courses in the same cycle as this provider
           -> { where(discarded_at: nil) },
           class_name: "Course",
           foreign_key: :accredited_provider_code,
           primary_key: :provider_code,
           inverse_of: :accrediting_provider

  has_many :training_partnerships, foreign_key: :accredited_provider_id, class_name: "ProviderPartnership", inverse_of: :accredited_provider
  has_many :training_partners, through: :training_partnerships, class_name: "Provider", source: :training_provider

  has_many :accredited_partnerships, foreign_key: :training_provider_id, class_name: "ProviderPartnership", inverse_of: :training_provider
  has_many :accredited_partners, through: :accredited_partnerships, class_name: "Provider", source: :accredited_provider

  normalizes :provider_code, with: ->(value) { value.upcase }
  normalizes :provider_name, with: lambda { |value|
    value
      .gsub(/\s+/, " ")        # Normalize spaces
      .strip                   # Remove leading/trailing spaces
      .then do |string|
        RubyPants.new(
          string,
          [2, :dashes],
          double_left_quote: "“",
          double_right_quote: "”",
          single_left_quote: "‘",
          single_right_quote: "’",
          ellipsis: "…",
          em_dash: "—",
          en_dash: "–",
        ).to_html
      end
  }

  delegate :year, to: :recruitment_cycle, prefix: true

  def rollable?
    Provider.where(id:).rollable.exists?
  end

  def rolled_over?
    RecruitmentCycle.upcoming_cycles_open_to_publish?
  end

  def can_be_rolled_over?
    recruitment_cycle.next.present? && !recruitment_cycle.next.providers.exists?(provider_code:)
  end

  # the providers that this provider is an accredited_provider for
  def training_providers
    Provider.where(id: current_accredited_courses.pluck(:provider_id))
  end

  def current_accredited_courses
    accredited_courses.includes(:provider).where(provider: { recruitment_cycle: })
  end

  # Providers that rollover copies to the next cycle: kept providers with a
  # rollable course of their own, and kept providers that ratify a rollable
  # course of a kept training provider in the same cycle.
  # Both checks are EXISTS subqueries tied to the outer provider row, so a
  # check for one provider only reads that provider's courses.
  scope :rollable, lambda {
    rollable_courses = Course.rollable
    own = rollable_courses.where("course.provider_id = provider.id")
    ratified = rollable_courses
      .joins("INNER JOIN provider training_provider ON training_provider.id = course.provider_id")
      .where("training_provider.discarded_at IS NULL")
      .where("course.accredited_provider_code = provider.provider_code")
      .where("training_provider.recruitment_cycle_id = provider.recruitment_cycle_id")

    where(own.arel.exists).or(where(ratified.arel.exists)).kept
  }

  scope :accredited, -> { where(accredited: true) }
  scope :by_provider_code, lambda { |provider_code|
    where("lower(provider_code) = ?", provider_code.to_s.downcase).first!
  }

  scope :changed_since, lambda { |time|
    if time.present?
      where("provider.changed_at > ?", time)
    else
      where.not(changed_at: nil)
    end.order(:changed_at, :id)
  }

  scope :by_name_ascending, -> { order(provider_name: :asc) }
  scope :by_name_descending, -> { order(provider_name: :desc) }

  scope :by_provider_name, lambda { |provider_name|
    order(
      Arel.sql(
        "CASE WHEN provider.provider_name = #{connection.quote(provider_name)} THEN '1' END",
      ),
    )
  }

  scope :with_courses_visible_in_find, lambda {
    visible_courses = Course.kept.visible_in_find

    where(id: visible_courses.select(:provider_id))
      .or(where(provider_code: visible_courses.select(:accredited_provider_code)))
  }

  scope :in_current_cycle, -> { where(recruitment_cycle: RecruitmentCycle.current_recruitment_cycle) }

  scope :in_next_cycle, -> { where(recruitment_cycle: RecruitmentCycle.next_recruitment_cycle) }

  scope :in_cycle, ->(recruitment_cycle) { where(recruitment_cycle:) }

  scope :not_geocoded, -> { where(latitude: nil, longitude: nil).or where(region_code: nil) }

  scope :with_provider_types, ->(provider_types) { where(provider_type: provider_types) }

  scope :with_region_codes, ->(region_codes) { where(region_code: region_codes) }

  scope :with_can_sponsor_skilled_worker_visa, ->(can_sponsor_skilled_worker_visa) { where(can_sponsor_skilled_worker_visa:) }

  scope :with_can_sponsor_student_visa, ->(can_sponsor_student_visa) { where(can_sponsor_student_visa:) }

  validates :train_with_us, words_count: { maximum: 250, message: "^Reduce the word count for training with you" }
  validates :train_with_disability, words_count: { maximum: 250, message: "^Reduce the word count for training with disabilities and other needs" }

  validates :email, email_address: true, if: :email_changed?

  validates :provider_name, presence: true, length: { maximum: 100 }

  validates :provider_code, presence: true, uniqueness: { scope: :recruitment_cycle, conditions: -> { with_discarded } }
  validates :provider_code, length: { is: 3 }, if: -> { persisted? && will_save_change_to_provider_code? }
  validates :provider_code,
            format: { with: PROVIDER_CODE_FORMAT },
            if: -> { persisted? && will_save_change_to_provider_code? && provider_code.to_s.length == 3 }

  validates :provider_type, presence: true

  validates :telephone, phone: true, if: :telephone_changed?

  validates :ukprn, ukprn_format: { allow_blank: false }, on: :update

  validates :urn, reference_number_format: { allow_blank: true, minimum: 5, maximum: 6, message: "Provider URN must be 5 or 6 numbers" }, if: :lead_school?

  validates :train_with_us, presence: true, on: :update, if: :train_with_us_changed?
  validates :train_with_disability, presence: true, on: :update, if: :train_with_disability_changed?

  validates :accredited_provider_number, accredited_provider_number_format: true, if: :accredited?

  validate :accredited_provider_type
  validate :provider_code_remains_editable, if: -> { persisted? && will_save_change_to_provider_code? }

  validates :about_us, words_count: { maximum: 100 }
  validates :value_proposition, words_count: { maximum: 100 }

  def accredited_provider_type
    return unless accredited?

    errors.add(:accredited, :invalid_provider_type) unless provider_type.to_s.in?(%w[scitt university])
  end

  def provider_code_remains_editable
    if has_had_published_course?
      errors.add(:provider_code, :published_course)
    elsif ratifying_training_partner_course?
      errors.add(:provider_code, :ratifying_course)
    end
  end

  acts_as_mappable lat_column_name: :latitude, lng_column_name: :longitude

  before_discard do
    discard_courses
    discard_sites
  end

  pg_search_scope :provider_search,
                  against: %i[provider_code provider_name ukprn],
                  using: { tsearch: { prefix: true } }

  pg_search_scope :course_search,
                  associated_against: {
                    courses: %i[course_code],
                  }, using: { tsearch: { prefix: true } }

  pg_search_scope :provider_name_search,
                  against: %i[provider_name],
                  using: { tsearch: { prefix: true } }

  pg_search_scope :accredited_provider_search,
                  against: %i[ukprn provider_name postcode],
                  using: {
                    tsearch: {
                      prefix: true,
                      tsvector_column: "searchable",
                    },
                  }

  accepts_nested_attributes_for :sites
  accepts_nested_attributes_for :organisations

  attr_accessor :skip_geocoding

  after_commit :geocode_provider, unless: :skip_geocoding
  after_commit :expire_find_providers_list_cache, if: :find_providers_list_stale?

  def geocode_provider
    GeocodeJob.perform_later("Provider", id) if needs_geolocation?
  end

  def find_providers_list_stale?
    return false unless recruitment_cycle&.year.to_s == Find::CycleTimetable.current_year.to_s

    destroyed? ||
      saved_change_to_provider_code? ||
      saved_change_to_provider_name? ||
      saved_change_to_discarded_at?
  end

  def expire_find_providers_list_cache
    ProvidersCache.new.expire_cache
  end

  def needs_geolocation?
    full_address.present? && (
      latitude.nil? || longitude.nil? || address_changed?
    )
  end

  def full_address
    address = [provider_name, address1, address2, address3, town, address4, postcode]

    return "" if address.all?(&:blank?)

    address.compact.join(", ")
  end

  def full_address_with_breaks
    [address1, address2, address3, town, address4, postcode].map { |line| ERB::Util.html_escape(line) }.compact_blank.join("<br> ").html_safe
  end

  def address_changed?
    saved_change_to_provider_name? ||
      saved_change_to_address1? ||
      saved_change_to_address2? ||
      saved_change_to_address3? ||
      saved_change_to_town? ||
      saved_change_to_address4? ||
      saved_change_to_postcode?
  end

  # Currently Provider#contact_info isn't used but will likely be needed when
  # we need to expose the candidate-facing contact info.
  #
  # When the time comes:
  # - rename this method to reflect that it's the candidate-facing contact
  # - resurrect the tests which were stripped from models/provider_spec.rb
  #
  # def contact_info
  #   self
  #     .attributes_before_type_cast
  #     .slice('address1', 'address2', 'address3', 'town', 'address4', 'postcode', 'region_code', 'telephone', 'email')
  # end

  # This is used by the providers index; it is a replacement for `.includes(:courses)`,
  # but it only fetches the counts for the associated courses. By not fetching all the
  # course objects for 1000+ providers, the db query runs much faster, and the view spends
  # less time rendering because there's less data to comb through.
  def self.include_courses_counts
    joins(
      <<~EOSQL,
        LEFT OUTER JOIN (
          SELECT b.provider_id, COUNT(*) courses_count
          FROM course b
          WHERE b.discarded_at IS NULL
          GROUP BY b.provider_id
        ) a ON a.provider_id = provider.id
      EOSQL
    ).select("provider.*, COALESCE(a.courses_count, 0) AS included_courses_count")
  end

  def self.include_accredited_courses_counts(provider_code)
    joins(
      <<~EOSQL,
        LEFT OUTER JOIN (
          SELECT b.provider_id, COUNT(*) courses_count
          FROM course b
          WHERE b.discarded_at IS NULL
          AND b.accredited_provider_code = #{ActiveRecord::Base.connection.quote(provider_code)}
          GROUP BY b.provider_id
        ) a ON a.provider_id = provider.id
      EOSQL
    ).select("provider.*, COALESCE(a.courses_count, 0) AS included_accredited_courses_count")
  end

  def self.accrediteds
    %w[accredited_provider not_an_accredited_provider]
  end

  def courses_count
    has_attribute?("included_courses_count") ? included_courses_count : courses.size
  end

  def accredited_courses_count
    has_attribute?("included_accredited_courses_count") ? included_accredited_courses_count : 0
  end

  def update_changed_at(time: Time.zone.now)
    # Changed_at represents changes to related records as well as provider
    # itself, so we don't want to alter the semantics of updated_at which
    # represents changes to just the provider record.
    update_columns changed_at: time
  end

  # This reflects the fact that organisations should actually be a has_one.
  def organisation
    organisations.first
  end

  def to_s
    "#{provider_name} (#{provider_code}) [#{recruitment_cycle}]"
  end

  def name_and_code
    "#{provider_name} (#{provider_code})"
  end

  def next_available_course_code
    services[:generate_unique_course_code].execute(
      existing_codes: courses.order(:course_code).pluck(:course_code),
    )
  end

  def discard_courses
    courses.each(&:discard)
  end

  def discard_sites
    sites.each(&:discard)
  end

  def declared_visa_sponsorship?
    !can_sponsor_student_visa.nil? && !can_sponsor_skilled_worker_visa.nil?
  end

  def can_sponsor_all_visas?
    can_sponsor_student_visa && can_sponsor_skilled_worker_visa
  end

  def can_only_sponsor_student_visa?
    can_sponsor_student_visa && !can_sponsor_skilled_worker_visa
  end

  def can_only_sponsor_skilled_worker_visa?
    !can_sponsor_student_visa && can_sponsor_skilled_worker_visa
  end

  def cannot_sponsor_visas?
    can_sponsor_student_visa == false && can_sponsor_skilled_worker_visa == false
  end

  def from_next_recruitment_cycle
    Provider.joins(:recruitment_cycle).where(recruitment_cycle: { year: Find::CycleTimetable.next_year.to_s }).find_by(provider_code:)
  end

  # Set on publish and kept after withdrawal, including when the course is later discarded.
  def has_had_published_course?
    Course.with_discarded.where(provider_id: id).where.not(first_published_at: nil).exists?
  end

  # Own published courses lock the code. An accredited provider is also locked
  # while they ratify a course run by a training partner in this cycle.
  def provider_code_locked?
    has_had_published_course? || ratifying_training_partner_course?
  end

  def ratifying_training_partner_course?
    return false unless accredited_in_database

    Course.where(
      provider_id: training_partners.select(:id),
      accredited_provider_code: provider_code_in_database,
    ).exists?
  end

private

  def retarget_user_notifications
    old_code, new_code = saved_change_to_provider_code
    notifications = UserNotification.where(provider_code: old_code)
    old_code_still_used = Provider.with_discarded.where(provider_code: old_code).where.not(id:).exists?
    notifications = notifications.where(user_id: user_permissions.select(:user_id)) if old_code_still_used

    notifications.find_each do |notification|
      already_notified = UserNotification.exists?(user_id: notification.user_id, provider_code: new_code)

      if already_notified
        notification.destroy! unless old_code_still_used
      elsif old_code_still_used
        notification.dup.update!(provider_code: new_code)
      else
        notification.update!(provider_code: new_code)
      end
    end
  end

  def update_courses_program_type
    courses.each do |course|
      Courses::AssignProgramTypeService.new.execute(course.funding, course)
      course.save
    end
  end

  scope :course_code_search, ->(course_code) { joins(:courses).merge(Course.case_insensitive_search(course_code)) }

  def searchable_vector_value
    [
      ukprn,
      provider_name,
      name_normalised,
      postcode,
      postcode&.delete(" "),
    ].join(" ")
  end

  def name_normalised = StripPunctuationService.call(string: provider_name)

  def set_defaults
    self.year_code ||= recruitment_cycle.year
  end

  def services
    return @services if @services.present?

    @services = Dry::Container.new
    @services.register(:generate_unique_course_code) do
      Providers::GenerateUniqueCourseCodeService.new(
        generate_course_code_service: Providers::GenerateCourseCodeService.new,
      )
    end
  end
end
