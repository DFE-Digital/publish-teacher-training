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

      # A browser submits every input, including untouched blank text areas.
      # Compare typed fees and normalise line endings so only deliberate edits
      # (including clearing a value) travel to other courses.
      def changed_fields
        fields.reject do |field, value|
          comparable(field, value) == comparable(field, course.public_send(field))
        end
      end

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

      def comparable(field, value)
        Course.type_for_attribute(field.to_s).cast(value).to_s.gsub("\r\n", "\n")
      end

      def compute_fields
        course.attributes.symbolize_keys.slice(*FIELDS).merge(new_attributes).symbolize_keys
      end
    end
  end
end
