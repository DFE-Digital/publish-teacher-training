# frozen_string_literal: true

module Publish
  module Fields
    class FeesAndFinancialSupportForm < BaseModelForm
      alias_method :course, :model
      delegate :fee_based?, to: :course

      FIELDS = %i[fee_uk_eu fee_international fee_schedule additional_fees financial_support].freeze

      attr_accessor(*FIELDS)

      validates :fee_schedule, words_count: { maximum: 50, message: :too_long }
      validates :additional_fees, words_count: { maximum: 50, message: :too_long }
      validates :financial_support, words_count: { maximum: 50, message: :too_long }

      validates :fee_uk_eu, presence: true, if: :fee_based?
      validates :fee_uk_eu,
                numericality: { allow_blank: true,
                                only_integer: true,
                                greater_than_or_equal_to: 0,
                                less_than_or_equal_to: 100_000 },
                if: :fee_based?

      validates :fee_international, presence: true, if: -> { fee_based? && course.can_sponsor_student_visa? }
      validates :fee_international,
                numericality: { allow_blank: true,
                                only_integer: true,
                                greater_than_or_equal_to: 0,
                                less_than_or_equal_to: 100_000 },
                if: :fee_based?

      def save!
        course.transaction do
          next false unless super

          # Upgrade the same draft that Course#validate_enrichment_publishable checks, even on an unchanged save.
          draft = course.enrichments.select(&:draft?).last
          draft.update!(version: 2) if draft&.version == 1
          true
        end
      end

    private

      def compute_fields
        course.attributes.symbolize_keys.slice(*FIELDS).merge(new_attributes).symbolize_keys
      end
    end
  end
end
