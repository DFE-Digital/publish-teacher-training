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

      validates :fee_uk_eu, presence: true, if: -> { fee_based? && fields.key?(:fee_uk_eu) }
      validates :fee_uk_eu,
                numericality: { allow_blank: true,
                                only_integer: true,
                                greater_than_or_equal_to: 0,
                                less_than_or_equal_to: 100_000 },
                if: :fee_based?

      validates :fee_international, presence: true, if: -> { fee_based? && fields.key?(:fee_international) && course.can_sponsor_student_visa? }
      validates :fee_international,
                numericality: { allow_blank: true,
                                only_integer: true,
                                greater_than_or_equal_to: 0,
                                less_than_or_equal_to: 100_000 },
                if: :fee_based?

      def initialize(course, params: {}, bulk_target: false)
        @bulk_target = bulk_target
        super(course, params:)
      end

      # Compare typed fees and ignore whitespace around text. Preserve the
      # formatting of an actual edit, and turn a deliberate clear into a blank.
      def changed_fields
        fields.each_with_object({}) do |(field, value), changes|
          next if comparable(field, value) == comparable(field, course.public_send(field))

          changes[field] = value.presence || ""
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
        return "" if value.blank?

        Course.type_for_attribute(field.to_s).cast(value).to_s.gsub("\r\n", "\n").strip
      end

      def assign_attributes_to_model
        course.assign_attributes(changed_fields)
      end

      def compute_fields
        # Only the source has to answer the whole form. Other courses may
        # still be drafts or have legacy text with a different word limit.
        edits = new_attributes.to_h.symbolize_keys.slice(*FIELDS)
        return edits if @bulk_target

        course.attributes.symbolize_keys.slice(*FIELDS).merge(edits)
      end
    end
  end
end
