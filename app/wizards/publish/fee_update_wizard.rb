# frozen_string_literal: true

module Publish
  # The existing fees form validates the input before handing off to this
  # journey. Keep the answers on the server, scoped to the editor and course.
  class FeeUpdateWizard < BaseWizard
    step :courses, CoursesStep
    commit_with Apply

    attr_accessor :course, :review_token, :updated_count

    def self.for(course:, user:, state_key: nil, **options)
      new(
        context: { course_id: course.id, provider_id: course.provider_id, year: course.recruitment_cycle_year },
        owner: user.id,
        state_key: state_key || SecureRandom.uuid,
        **options,
      ).tap { |wizard| wizard.course = course }
    end

    def source_token
      course.signed_id(purpose: [:fees, owner, course.changed_at.iso8601(6)])
    end

    def store_edit(form, goto_preview:)
      state_store.write(
        source_token:,
        fees: form.fields,
        changes: form.changed_fields,
        goto_preview:,
      )
    end

    def answers
      @answers ||= state_store.read
    end

    def current_edit?
      answers[:source_token] == source_token
    end

    def review
      @review ||= Review.new(self)
    end

    def build_step_path(helpers, step_id, **options)
      # The return destination still matters after the answers have gone.
      options[:goto_preview] = true if answers[:goto_preview]
      helpers.fee_update_publish_provider_recruitment_cycle_course_path(
        course.provider_code, course.recruitment_cycle_year, course.course_code, state_key:, step: step_id, **options
      )
    end

    def build_exit_path(helpers)
      helpers.fields_fees_and_financial_support_publish_provider_recruitment_cycle_course_path(
        course.provider_code, course.recruitment_cycle_year, course.course_code, state_key:, goto_preview: answers[:goto_preview]
      )
    end
  end
end
