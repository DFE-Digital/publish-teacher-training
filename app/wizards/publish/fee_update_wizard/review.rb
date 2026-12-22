# frozen_string_literal: true

module Publish
  class FeeUpdateWizard
    class Review
      attr_reader :selection, :changes, :forms

      def initialize(wizard, for_update: false)
        @wizard = wizard
        @selection = wizard.step(:courses)
        @changes = wizard.answers.fetch(:changes)
        @forms = matching_rows(for_update:).filter_map do |course|
          next if course[:content_status] == "withdrawn"

          form = Publish::Fields::FeesAndFinancialSupportForm.new(course, params: changes, bulk_target: course != wizard.course)
          form if selection.only_this_course? || form.changed_fields.any?
        end
      end

      def courses
        @courses ||= forms.map(&:course)
      end

      def live?
        courses.any? { |course| ::Courses::PublishRules::LiveOnFind.applies?(course, content_status: course[:content_status]) }
      end

      def errors
        @errors ||= forms.filter_map do |form|
          next if form.valid?

          I18n.t("publish.fees.invalid_course", course: form.course.name_and_code, error: form.errors.map(&:message).to_sentence)
        end
      end

      # The signature covers both what the user saw and which records they saw
      # it for. Only the signature travels back in the confirmation form.
      def token
        versions = courses.map { |course| [course.id, course.changed_at.iso8601(6), course[:content_status]] }
        data = [@wizard.state_key, @wizard.source_token, selection.scope, changes, versions, live?]
        Rails.application.message_verifier(:fee_review).generate(Digest::SHA256.hexdigest(data.to_json))
      end

    private

      def matching_rows(for_update:)
        # Lock in a consistent order on confirmation, then read the status and
        # fees of just those rows, including edits made while waiting for locks.
        candidates = selection.matching_courses
        ids = for_update ? candidates.order(:id).lock.pluck(:id) : candidates.select(:id)
        rows = Publish::Courses::Query.call(provider: @wizard.course.provider, params: { ids: })
        for_update ? rows.preload(:enrichments, :latest_enrichment, :subjects) : rows
      end
    end
  end
end
