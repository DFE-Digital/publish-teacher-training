# frozen_string_literal: true

module API
  module Public
    module V1
      class SerializableCourse < JSONAPI::Serializable::Resource
        extend JSONAPI::Serializable::Resource::ConditionalFields

        class << self
          # Attributes that should be nullified when the enrichment is version 2
          NULLIFY_ENRICHMENT_ATTRIBUTES = %i[about_course fee_details how_school_placements_work].freeze

          def enrichment_attribute(name, enrichment_name = name)
            attribute name do
              if NULLIFY_ENRICHMENT_ATTRIBUTES.include?(name) && @object.latest_published_enrichment&.version == 2
                nil
              else
                @object.latest_published_enrichment&.public_send(enrichment_name)
              end
            end
          end

          # Fees live on the course but, like enrichment content, are only
          # served once the course has been published.
          def fee_attribute(name, course_attribute = name)
            attribute name do
              published_enrichment = @object.latest_published_enrichment

              if published_enrichment.nil? || (NULLIFY_ENRICHMENT_ATTRIBUTES.include?(name) && published_enrichment.version == 2)
                nil
              else
                @object.public_send(course_attribute)
              end
            end
          end
        end

        type "courses"

        belongs_to :accredited_body do
          data { @object.accrediting_provider }
        end

        belongs_to :provider
        belongs_to :recruitment_cycle

        attributes :age_maximum,
                   :age_minimum,
                   :created_at,
                   :gcse_subjects_required,
                   :level,
                   :name,
                   :program_type,
                   :qualifications,
                   :study_mode,
                   :uuid,
                   :degree_grade,
                   :degree_subject_requirements,
                   :accept_pending_gcse,
                   :accept_gcse_equivalency,
                   :accept_english_gcse_equivalency,
                   :accept_maths_gcse_equivalency,
                   :accept_science_gcse_equivalency,
                   :additional_gcse_equivalencies,
                   :can_sponsor_skilled_worker_visa,
                   :can_sponsor_student_visa,
                   :campaign_name,
                   :application_status,
                   :training_route,
                   :degree_type

        attribute :school_experience_required, if: -> { @object.recruitment_cycle_after?(2026) } do
          @object.school_experience_required
        end

        attribute :school_experience_required_content, if: -> { @object.recruitment_cycle_after?(2026) } do
          @object.school_experience_required_content
        end

        attribute :bursary_amount do
          course_incentive.bursary_amount
        end

        attribute :bursary_requirements do
          CourseIncentive::View.new(course_incentive).bursary_requirements
        end

        attribute :scholarship_amount do
          course_incentive.scholarship_amount
        end

        attribute :about_accredited_body do
          @object.ratifying_provider_description
        end

        attribute :accredited_body_code do
          @object.accredited_provider_code
        end

        attribute :applications_open_from do
          @object.recruitment_cycle&.application_start_date&.iso8601
        end

        attribute :changed_at do
          @object.changed_at&.iso8601
        end

        attribute :code do
          @object.course_code
        end

        attribute :created_at do
          @object.created_at&.iso8601
        end

        # Apply stores this as exposed_in_find and treats it as whether a
        # candidate can apply. Publication covers that, including withdrawn
        # courses, without inspecting SiteStatus.
        attribute :findable do
          @object.is_published?
        end

        attribute :has_early_career_payments do
          course_incentive.has_early_career_payments?
        end

        attribute :has_scholarship do
          course_incentive.has_scholarship?
        end

        attribute :is_send do
          @object.is_send?
        end

        attribute :last_published_at do
          @object.last_published_at&.iso8601
        end

        %i[open_for_applications has_vacancies running].each do |attribute_name|
          attribute attribute_name do
            @object.is_published? &&
              applications_have_opened? &&
              @object.application_status_open?
          end
        end

        attribute :required_qualifications_english do
          @object.english
        end

        attribute :required_qualifications_maths do
          @object.maths
        end

        attribute :required_qualifications_science do
          @object.science
        end

        attribute :start_date do
          @object.start_date&.strftime("%B %Y")
        end

        attribute :state do
          @object.content_status
        end

        attribute :summary do
          @object.summary
        end

        attribute :subject_codes do
          @object.subjects.map(&:subject_code).compact
        end

        attribute :required_qualifications do
          @object.required_qualifications
        end

        attribute :funding_type do
          @object.funding
        end

        attribute :visa_sponsorship_application_deadline_at do
          @object.visa_sponsorship_application_deadline_at&.iso8601
        end

        # Not memoized because JSONAPI::Serializable::Resource freezes instances after initialize
        def course_incentive
          CourseIncentive.new(@object)
        end

        def applications_have_opened?
          opens_on = @object.recruitment_cycle&.application_start_date
          opens_on.present? && opens_on <= Time.zone.now
        end

        fee_attribute :additional_fees
        fee_attribute :fee_details
        fee_attribute :fee_international
        fee_attribute :fee_domestic, :fee_uk_eu
        fee_attribute :fee_schedule
        fee_attribute :financial_support

        enrichment_attribute :about_course
        enrichment_attribute :assessment_methods
        enrichment_attribute :course_length
        enrichment_attribute :duration_per_school
        enrichment_attribute :how_school_placements_work
        enrichment_attribute :interview_process
        enrichment_attribute :interview_location
        enrichment_attribute :other_requirements
        enrichment_attribute :personal_qualities
        enrichment_attribute :placement_school_activities
        enrichment_attribute :placement_selection_criteria
        enrichment_attribute :salary_details
        enrichment_attribute :salary_fee_details
        enrichment_attribute :support_and_mentorship
        enrichment_attribute :theoretical_training_activities
        enrichment_attribute :theoretical_training_duration
        enrichment_attribute :theoretical_training_location
      end
    end
  end
end
